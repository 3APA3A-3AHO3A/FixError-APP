package app.fixerror.client

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import java.io.File

/** Плитка в шторке: включить или выключить VPN одним касанием. */
class VpnTile : TileService() {
    companion object {
        fun refresh(ctx: Context) {
            try {
                TileService.requestListeningState(ctx, ComponentName(ctx, VpnTile::class.java))
            } catch (_: Exception) {
            }
        }
    }

    override fun onStartListening() {
        update()
    }

    override fun onClick() {
        val running = FixVpnService.state == "running" || FixVpnService.state == "starting"
        if (running) {
            startService(Intent(this, FixVpnService::class.java).setAction(FixVpnService.ACTION_STOP))
        } else {
            val ready = VpnService.prepare(this) == null &&
                File(FixVpnService.coreHome(this), "config.yaml").exists()
            if (ready) {
                val i = Intent(this, FixVpnService::class.java).setAction(FixVpnService.ACTION_START)
                if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
            } else {
                openApp()
            }
        }
        qsTile?.apply {
            state = if (running) Tile.STATE_INACTIVE else Tile.STATE_ACTIVE
            updateTile()
        }
    }

    @Suppress("DEPRECATION")
    private fun openApp() {
        val i = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(
                android.app.PendingIntent.getActivity(
                    this, 0, i, android.app.PendingIntent.FLAG_IMMUTABLE
                )
            )
        } else {
            startActivityAndCollapse(i)
        }
    }

    private fun update() {
        val t = qsTile ?: return
        val on = FixVpnService.state == "running"
        t.state = if (on) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        if (Build.VERSION.SDK_INT >= 29) t.subtitle = if (on) "Защищено" else "Выключен"
        t.updateTile()
    }
}
