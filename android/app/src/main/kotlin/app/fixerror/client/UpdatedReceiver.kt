package app.fixerror.client

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * После самообновления Android не открывает приложение заново: пользователь
 * остаётся на рабочем столе. Показываем уведомление, по которому FixError
 * открывается. Только если обновление ставило само приложение.
 */
class UpdatedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val sp = context.getSharedPreferences("app", Context.MODE_PRIVATE)
        if (!sp.getBoolean(SELF_UPDATE, false)) return
        sp.edit().remove(SELF_UPDATE).apply()
        ProviderCheckJob.notify(
            context, NOTIFY_ID, "FixError обновлён", "Нажмите, чтобы открыть", null,
            channel = "app-update", channelName = "Обновления приложения",
        )
    }

    companion object {
        const val SELF_UPDATE = "selfUpdate"
        private const val NOTIFY_ID = 7301
    }
}
