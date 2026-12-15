package app.fixerror.client

import android.content.Intent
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
