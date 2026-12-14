package app.fixerror.client

import android.content.Intent
import android.net.VpnService
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPrepare: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fixerror/core")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "paths" -> {
                        val home = FixVpnService.coreHome(this)
                        result.success(mapOf("home" to home.path, "log" to "${home.path}/core.log"))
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
                            "since" to FixVpnService.since,
                        )
                    )
                    else -> result.notImplemented()
                }
            }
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
    }
}
