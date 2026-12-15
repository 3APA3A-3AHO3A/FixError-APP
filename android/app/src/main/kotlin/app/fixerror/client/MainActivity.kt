package app.fixerror.client

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.VpnService
import android.os.Build
import android.provider.Settings
import java.security.MessageDigest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var pendingPrepare: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private var pendingLink: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingLink = linkOf(intent)
        ProviderCheckJob.schedule(this)
        askNotifications()
        registerInstallReceiver()
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fixerror/core")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "paths" -> {
                    val home = FixVpnService.coreHome(this)
                    result.success(mapOf("home" to home.path, "log" to "${home.path}/core.log", "device" to deviceId()))
                }
                "prepare" -> {
                    val intent = VpnService.prepare(this)
                    if (intent == null) {
                        result.success(true)
                    } else {
                        pendingPrepare = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_VPN)
                    }
                }
                "start" -> {
                    val i = Intent(this, FixVpnService::class.java)
                        .setAction(FixVpnService.ACTION_START)
                    if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
                    result.success(null)
                }
                "stop" -> {
                    startService(
                        Intent(this, FixVpnService::class.java)
                            .setAction(FixVpnService.ACTION_STOP)
                    )
                    result.success(null)
                }
                "status" -> result.success(
                    mapOf(
                        "state" to FixVpnService.state,
                        "pid" to FixVpnService.corePid,
                        "uptime" to FixVpnService.since.let {
                            if (it > 0) android.os.SystemClock.elapsedRealtime() - it else 0L
                        },
                    )
                )
                "takeLink" -> {
                    result.success(pendingLink)
                    pendingLink = null
                }
                "apps" -> thread {
                    val list = installedApps()
                    runOnUiThread { result.success(list) }
                }
                "appIcon" -> {
                    val pkg = call.arguments as String
                    thread {
                        val png = iconPng(pkg)
                        runOnUiThread { result.success(png) }
                    }
                }
                "probeStart" -> {
                    @Suppress("UNCHECKED_CAST")
                    val a = call.arguments as Map<String, String>
                    result.success(Probe.start(this, a["home"]!!, a["config"]!!))
                }
                "probeStop" -> {
                    Probe.stop()
                    result.success(null)
                }
                "abis" -> result.success(Build.SUPPORTED_ABIS.toList())
                "installApk" -> {
                    @Suppress("UNCHECKED_CAST")
                    val a = call.arguments as Map<String, String>
                    thread {
                        val r = try {
                            installApk(File(a["path"]!!), a["sha256"]!!)
                        } catch (e: Exception) {
                            e.message ?: e.javaClass.simpleName
                        }
                        runOnUiThread { result.success(r) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Android 13+: уведомления (VPN и провайдера) нужно разрешить; спрашиваем один раз. */
    private fun askNotifications() {
        if (Build.VERSION.SDK_INT < 33) return
        if (checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) return
        val sp = getSharedPreferences("app", MODE_PRIVATE)
        if (sp.getBoolean("notifyAsked", false)) return
        sp.edit().putBoolean("notifyAsked", true).apply()
        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val link = linkOf(intent) ?: return
        val ch = channel
        if (ch == null) pendingLink = link else ch.invokeMethod("link", link)
    }

    /** Ссылка на подписку из fixerror://, clash:// и подобных схем. */
    private fun linkOf(i: Intent?): String? {
        val data = i?.data ?: return null
        val scheme = data.scheme?.lowercase() ?: return null
        if (scheme !in setOf("fixerror", "clash", "clashmeta", "flclash", "mihomo")) return null
        return data.toString()
    }

    /** Приложения с иконкой в лаунчере, кроме самого FixError. */
    private fun installedApps(): List<Map<String, Any>> {
        val pm = packageManager
        val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val acts = pm.queryIntentActivities(main, 0)
        val seen = HashSet<String>()
        val out = ArrayList<Map<String, Any>>()
        for (a in acts) {
            val ai = a.activityInfo?.applicationInfo ?: continue
            if (ai.packageName == packageName || !seen.add(ai.packageName)) continue
            out.add(
                mapOf(
                    "package" to ai.packageName,
                    "label" to (pm.getApplicationLabel(ai)?.toString() ?: ai.packageName),
                    "system" to ((ai.flags and ApplicationInfo.FLAG_SYSTEM) != 0),
                )
            )
        }
        out.sortBy { (it["label"] as String).lowercase() }
        return out
    }

    private fun iconPng(pkg: String): ByteArray? = try {
        val d = packageManager.getApplicationIcon(pkg)
        val size = 96
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        d.setBounds(0, 0, size, size)
        d.draw(c)
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        out.toByteArray()
    } catch (_: Exception) {
        null
    }

    @Deprecated("startActivityForResult")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_VPN) {
            pendingPrepare?.success(resultCode == RESULT_OK)
            pendingPrepare = null
        }
    }

    companion object {
        private const val REQ_VPN = 1
        private const val REQ_NOTIFY = 2
        private const val ACTION_INSTALL = "app.fixerror.client.INSTALL_RESULT"
    }

    /**
     * Обновление приложения: сверяем SHA256 с релизом и отдаём APK системному
     * установщику через PackageInstaller. Ставит его всё равно Android после
     * подтверждения пользователем, и только с тем же ключом подписи.
     */
    private fun installApk(apk: File, sha256: String): String {
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            runOnUiThread {
                startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                )
            }
            return "permission"
        }
        val md = MessageDigest.getInstance("SHA-256")
        apk.inputStream().use { input ->
            val buf = ByteArray(1 shl 16)
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                md.update(buf, 0, n)
            }
        }
        val got = md.digest().joinToString("") { "%02x".format(it) }
        if (!got.equals(sha256, ignoreCase = true)) return "hash"
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(packageName)
        params.setSize(apk.length())
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            apk.inputStream().use { input ->
                session.openWrite("FixError.apk", 0, apk.length()).use { out ->
                    input.copyTo(out)
                    session.fsync(out)
                }
            }
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= 31) flags = flags or PendingIntent.FLAG_MUTABLE
            val pi = PendingIntent.getBroadcast(
                this, id, Intent(ACTION_INSTALL).setPackage(packageName), flags
            )
            getSharedPreferences("app", MODE_PRIVATE).edit()
                .putBoolean(UpdatedReceiver.SELF_UPDATE, true).apply()
            session.commit(pi.intentSender)
        }
        return "ok"
    }

    private val installReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (val st = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    val confirm = if (Build.VERSION.SDK_INT >= 33) {
                        intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(Intent.EXTRA_INTENT)
                    }
                    confirm?.let {
                        it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(it)
                    }
                }
                PackageInstaller.STATUS_SUCCESS -> {}
                PackageInstaller.STATUS_FAILURE_ABORTED -> {
                    clearSelfUpdate()
                    channel?.invokeMethod("install", mapOf("status" to "cancel"))
                }
                else -> {
                    clearSelfUpdate()
                    channel?.invokeMethod(
                        "install",
                        mapOf(
                            "status" to "fail",
                            "message" to (intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "код $st"),
                        )
                    )
                }
            }
        }
    }

    private var installRegistered = false

    private fun clearSelfUpdate() {
        getSharedPreferences("app", MODE_PRIVATE).edit().remove(UpdatedReceiver.SELF_UPDATE).apply()
    }

    private fun registerInstallReceiver() {
        if (installRegistered) return
        val f = IntentFilter(ACTION_INSTALL)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(installReceiver, f, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(installReceiver, f)
        }
        installRegistered = true
    }

    override fun onDestroy() {
        if (installRegistered) {
            unregisterReceiver(installReceiver)
            installRegistered = false
        }
        super.onDestroy()
    }

    /**
     * Постоянный идентификатор устройства для лимита устройств у провайдера.
     * ANDROID_ID не меняется при переустановке приложения (Android 8+: свой для
     * каждого ключа подписи и пользователя), поэтому переустановка не занимает
     * новое место в лимите. Наружу уходит только хэш.
     */
    private fun deviceId(): String {
        val id = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: return ""
        if (id.isEmpty() || id == "9774d56d682e549c") return ""
        val d = MessageDigest.getInstance("SHA-256").digest("fixerror-hwid:$id".toByteArray())
        return d.take(16).joinToString("") { "%02x".format(it) }
    }
}
