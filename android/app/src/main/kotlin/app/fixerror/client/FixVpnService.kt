package app.fixerror.client

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log
import java.io.File
import kotlin.concurrent.thread

/**
 * VPN: открывает TUN через VpnService и запускает ядро отдельным процессом,
 * передавая ему дескриптор TUN (в конфиге ядра tun.file-descriptor: 3).
 * Само приложение (и процесс ядра, у него тот же UID) исключено из VPN,
 * поэтому соединения ядра к серверам идут мимо туннеля.
 */
class FixVpnService : VpnService() {
    companion object {
        const val ACTION_START = "app.fixerror.client.START"
        const val ACTION_STOP = "app.fixerror.client.STOP"
        private const val CHANNEL = "vpn"
        private const val NOTIFICATION_ID = 1
        private const val TAG = "FixVpn"

        /** Состояние для интерфейса: stopped, starting, running, error: … */
        @Volatile var state: String = "stopped"
            private set

        @Volatile var corePid: Int = 0
            private set

        /** Когда подключились (мс), 0 — не подключены. */
        @Volatile var since: Long = 0
            private set

        /**
         * Папка ядра. Только для владельца: в ней сокет управления ядром,
         * который пускает без секрета (доступ к нему — правами папки).
         */
        fun coreHome(service: android.content.Context): File =
            File(service.filesDir, "core").apply {
                mkdirs()
                setReadable(false, false); setReadable(true, true)
                setWritable(false, false); setWritable(true, true)
                setExecutable(false, false); setExecutable(true, true)
            }
    }

    private var tun: ParcelFileDescriptor? = null
    @Volatile private var stopping = false

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> stopVpn("stopped")
            else -> startVpn()
        }
        return START_NOT_STICKY
    }

    private fun startVpn() {
        // Ядро для пинга без VPN больше не нужно: дальше меряет основное.
        Probe.stop()
        goForeground()
        if (corePid != 0) return
        stopping = false
        state = "starting"

        val home = coreHome(this)
        val config = File(home, "config.yaml")
        if (!config.exists()) return fail("нет конфига ядра")
        val exe = File(applicationInfo.nativeLibraryDir, "libprizrak.so")
        if (!exe.exists()) return fail("в сборке нет ядра (libprizrak.so)")

        val net = tunNet(home)
        val pfd = try {
            Builder()
                .setSession("FixError")
                .setMtu(9000)
                .addAddress(net.v4, 30)
                .addRoute("0.0.0.0", 0)
                .addAddress(net.v6, 126)
                .addRoute("::", 0)
                .addDnsServer(net.dns)
                .setBlocking(false)
                .also { if (Build.VERSION.SDK_INT >= 29) it.setMetered(false) }
                .also { applySplit(it, home) }
                .establish()
        } catch (e: Exception) {
            return fail("TUN: ${e.message}")
        } ?: return fail("VPN не разрешён")
        tun = pfd

        val pid = try {
            // Часовой пояс телефона: без него Go в ядре пишет время журнала не в том поясе.
            android.system.Os.setenv("TZ", java.util.TimeZone.getDefault().id, true)
            CoreProcess.nativeStart(
                arrayOf(exe.path, "-d", home.path, "-f", config.path),
                pfd.fd,
                File(home, "core.log").path,
            )
        } catch (e: Exception) {
            return fail("запуск ядра: ${e.message}")
        }
        corePid = pid
        // Монотонные часы: перевод времени на телефоне не сбивает таймер подключения.
        since = android.os.SystemClock.elapsedRealtime()
        state = "running"
        VpnTile.refresh(this)
        Log.i(TAG, "core started, pid $pid")

        thread(name = "core-wait", isDaemon = true) {
            val code = CoreProcess.nativeWait(pid)
            Log.i(TAG, "core exited: $code")
            corePid = 0
            if (!stopping) {
                stopVpn("error: ядро завершилось с кодом $code, см. журнал")
            }
        }
    }

    private class TunNet(val v4: String, val dns: String, val v6: String)

    /**
     * Адреса TUN: свои на каждую установку, а не 172.19.0.1 и fdfe:dcba:9876::1,
     * как у всех клиентов Clash, — по ним другие приложения узнают клиент.
     * Хранятся в tun-net, чтобы не меняться от подключения к подключению.
     */
    private fun tunNet(home: File): TunNet {
        val f = File(home, "tun-net")
        try {
            val p = f.readText().trim().split(' ')
            if (p.size == 3) return TunNet(p[0], p[1], p[2])
        } catch (_: Exception) {
        }
        val r = java.security.SecureRandom()
        val a = 16 + r.nextInt(16)
        val b = r.nextInt(256)
        val c = r.nextInt(64) * 4
        val h = List(3) { String.format("%04x", r.nextInt(0x10000)) }
        val net = TunNet(
            "172.$a.$b.${c + 1}",
            "172.$a.$b.${c + 2}",
            "fd${String.format("%02x", r.nextInt(256))}:${h[0]}:${h[1]}:${h[2]}::1",
        )
        try {
            f.writeText("${net.v4} ${net.dns} ${net.v6}")
        } catch (e: Exception) {
            Log.w(TAG, "tun-net: ${e.message}")
        }
        return net
    }

    /**
     * Раздельное туннелирование из split.json (пишет интерфейс):
     * {"mode": "off" | "exclude" | "only", "apps": ["пакет", …]}.
     * Само приложение (и ядро, у него тот же UID) в туннель не попадает никогда.
     */
    private fun applySplit(b: Builder, home: File) {
        var mode = "off"
        val apps = mutableListOf<String>()
        try {
            val f = File(home, "split.json")
            if (f.exists()) {
                val j = org.json.JSONObject(f.readText())
                mode = j.optString("mode", "off")
                val a = j.optJSONArray("apps")
                if (a != null) for (i in 0 until a.length()) apps.add(a.getString(i))
            }
        } catch (e: Exception) {
            Log.w(TAG, "split.json: ${e.message}")
        }
        if (mode == "only" && apps.any { it != packageName }) {
            for (p in apps) if (p != packageName) {
                try { b.addAllowedApplication(p) } catch (_: Exception) {}
            }
        } else {
            b.addDisallowedApplication(packageName)
            if (mode == "exclude") for (p in apps) if (p != packageName) {
                try { b.addDisallowedApplication(p) } catch (_: Exception) {}
            }
        }
    }

    private fun stopVpn(finalState: String) {
        stopping = true
        val pid = corePid
        if (pid != 0) {
            CoreProcess.nativeSignal(pid, CoreProcess.SIGTERM)
            thread(isDaemon = true) {
                Thread.sleep(3000)
                if (corePid == pid) CoreProcess.nativeSignal(pid, CoreProcess.SIGKILL)
            }
        }
        try { tun?.close() } catch (_: Exception) {}
        tun = null
        since = 0
        state = finalState
        VpnTile.refresh(this)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun fail(message: String) {
        Log.w(TAG, message)
        stopVpn("error: $message")
    }

    override fun onRevoke() {
        stopVpn("stopped")
    }

    override fun onDestroy() {
        if (!stopping) stopVpn("stopped")
        super.onDestroy()
    }

    private fun goForeground() {
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "VPN", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, FixVpnService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val n = builder
            .setContentTitle("FixError")
            .setContentText("Защищено")
            .setSmallIcon(R.drawable.ic_stat_fixerror)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(null, "Отключить", stop).build()
            )
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION_ID, n)
        }
    }
}
