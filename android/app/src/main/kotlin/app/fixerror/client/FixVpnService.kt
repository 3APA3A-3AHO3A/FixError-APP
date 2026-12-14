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

        fun coreHome(service: android.content.Context): File =
            File(service.filesDir, "core").apply { mkdirs() }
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
        goForeground()
        if (corePid != 0) return
        stopping = false
        state = "starting"

        val home = coreHome(this)
        val config = File(home, "config.yaml")
        if (!config.exists()) return fail("нет конфига ядра")
        val exe = File(applicationInfo.nativeLibraryDir, "libprizrak.so")
        if (!exe.exists()) return fail("в сборке нет ядра (libprizrak.so)")

        val pfd = try {
            Builder()
                .setSession("FixError")
                .setMtu(9000)
                .addAddress("172.19.0.1", 30)
                .addRoute("0.0.0.0", 0)
                .addAddress("fdfe:dcba:9876::1", 126)
                .addRoute("::", 0)
                .addDnsServer("172.19.0.2")
                .addDisallowedApplication(packageName)
                .setBlocking(false)
                .also { if (Build.VERSION.SDK_INT >= 29) it.setMetered(false) }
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
        since = System.currentTimeMillis()
        state = "running"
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
        val n = builder
            .setContentTitle("FixError")
            .setContentText("VPN включён")
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION_ID, n)
        }
    }
}
