package app.fixerror.client

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.Base64
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread
import kotlin.math.ceil

/**
 * Фоновая проверка подписки: раз в несколько часов запрашивает заголовки
 * у провайдера (и только у него) и показывает уведомления: новое объявление
 * (announce), скорый конец подписки, заканчивающийся трафик.
 *
 * Что запрашивать, пишет приложение в notify-target.json; что уже показано —
 * notify-state.json. Провайдер может сузить виды уведомлений заголовком
 * fixerror-notify (announce, expiry, traffic или off), человек — выключить
 * их в настройках (prefs.json, notify).
 */
class ProviderCheckJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        thread {
            try {
                check(this)
            } catch (_: Throwable) {
                // следующая попытка — по расписанию
            }
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters) = true

    companion object {
        private const val JOB_ID = 4201
        private const val CHANNEL = "provider"
        private const val PERIOD_MS = 6L * 60 * 60 * 1000

        fun schedule(ctx: Context) {
            val js = ctx.getSystemService(JobScheduler::class.java) ?: return
            if (js.getPendingJob(JOB_ID) != null) return
            // Фоновая проверка не должна ронять запуск приложения ни при каких условиях.
            try {
                js.schedule(
                    JobInfo.Builder(JOB_ID, ComponentName(ctx, ProviderCheckJob::class.java))
                        .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                        .setPeriodic(PERIOD_MS)
                        .setPersisted(true)
                        .build()
                )
            } catch (e: Exception) {
                android.util.Log.w("FixError", "provider check job: ${e.message}")
            }
        }

        fun check(ctx: Context) {
            val home = FixVpnService.coreHome(ctx)
            val prefs = readJson(File(home, "prefs.json"))
            if (prefs?.optBoolean("notify", true) == false) return
            val target = readJson(File(home, "notify-target.json")) ?: return
            val url = target.optString("url")
            // Ссылка подписки содержит ключ доступа, а запрос — HWID: только https.
            if (!url.startsWith("https://")) return

            val conn = URL(url).openConnection() as HttpURLConnection
            val h = HashMap<String, String>()
            try {
                conn.connectTimeout = 20_000
                conn.readTimeout = 20_000
                target.optJSONObject("headers")?.let { hs ->
                    hs.keys().forEach { k -> conn.setRequestProperty(k, hs.optString(k)) }
                }
                if (conn.responseCode !in 200..299) return
                conn.headerFields.forEach { (k, v) -> if (k != null && v.isNotEmpty()) h[k.lowercase()] = v.last() }
            } finally {
                conn.disconnect()
            }

            val kinds = (h["fixerror-notify"] ?: "announce,expiry,traffic")
                .lowercase().split(',', ' ').map { it.trim() }.filter { it.isNotEmpty() }.toSet()
            if ("off" in kinds || "0" in kinds) return

            val stateFile = File(home, "notify-state.json")
            val state = readJson(stateFile) ?: JSONObject()
            // Название сервиса — profile-title (есть почти у всех), brand-name/servicename — запасные.
            val title = text(h["profile-title"])?.lineSequence()?.first()?.takeIf { it.isNotBlank() }
                ?: text(h["fixerror-brand-name"]) ?: text(h["flclashx-servicename"])
                ?: target.optString("title").ifEmpty { "FixError" }
            val renew = h["fixerror-renew-url"]?.takeIf { it.startsWith("https://") }

            if ("announce" in kinds) {
                val a = text(h["announce"]).orEmpty()
                val seen = state.optString("announce", "")
                if (a.isNotEmpty() && a != seen) {
                    val url2 = h["fixerror-announce-button-url"]?.takeIf { it.startsWith("https://") }
                    notify(ctx, 101, title, a, url2)
                }
                state.put("announce", a)
            }

            val info = userinfo(h["subscription-userinfo"])
            val expire = info["expire"] ?: 0L
            if ("expiry" in kinds && expire > 0) {
                val left = expire - System.currentTimeMillis() / 1000
                val days = ceil(left / 86400.0).toLong()
                val bucket = when {
                    left <= 0 -> "0"
                    days <= 1 -> "1"
                    days <= 3 -> "3"
                    else -> null
                }
                val key = "$expire:$bucket"
                if (bucket != null && state.optString("expiry") != key) {
                    val msg = when (bucket) {
                        "0" -> "Подписка закончилась. Продлите её, чтобы VPN снова работал."
                        "1" -> "Подписка закончится в течение суток."
                        else -> "Подписка закончится через ${days} ${daysWord(days)}."
                    }
                    notify(ctx, 102, title, msg, renew)
                }
                if (bucket != null) state.put("expiry", key)
            }

            val total = info["total"] ?: 0L
            if ("traffic" in kinds && total > 0) {
                val used = (info["upload"] ?: 0L) + (info["download"] ?: 0L)
                val bucket = when {
                    used >= total -> "100"
                    used * 10 >= total * 9 -> "90"
                    else -> null
                }
                val key = "$total:$expire:$bucket"
                if (bucket != null && state.optString("traffic") != key) {
                    val msg = if (bucket == "100") "Трафик закончился." else "Осталось меньше 10% трафика."
                    notify(ctx, 103, title, msg, renew)
                }
                if (bucket != null) state.put("traffic", key)
            }
            stateFile.writeText(state.toString())
        }

        private fun daysWord(n: Long): String {
            val m10 = n % 10
            val m100 = n % 100
            return when {
                m10 == 1L && m100 != 11L -> "день"
                m10 in 2L..4L && m100 !in 12L..14L -> "дня"
                else -> "дней"
            }
        }

        private fun userinfo(v: String?): Map<String, Long> {
            if (v == null) return emptyMap()
            return v.split(';').mapNotNull { part ->
                val kv = part.split('=', limit = 2)
                if (kv.size != 2) null else kv[0].trim().lowercase() to (kv[1].trim().toDoubleOrNull()?.toLong() ?: 0L)
            }.toMap()
        }

        /** Текст заголовка: обычный или base64:… */
        private fun text(v: String?): String? {
            val s = v?.trim() ?: return null
            if (s.isEmpty()) return null
            if (s.startsWith("base64:")) {
                return try {
                    String(Base64.decode(s.substring(7), Base64.DEFAULT), Charsets.UTF_8).trim()
                } catch (_: IllegalArgumentException) {
                    null
                }
            }
            return s
        }

        private fun readJson(f: File): JSONObject? = try {
            if (f.exists()) JSONObject(f.readText()) else null
        } catch (_: Exception) {
            null
        }

        fun notify(
            ctx: Context,
            id: Int,
            title: String,
            text: String,
            link: String?,
            channel: String = CHANNEL,
            channelName: String = "Сообщения провайдера",
        ) {
            val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
            if (Build.VERSION.SDK_INT >= 26) {
                nm.createNotificationChannel(
                    NotificationChannel(channel, channelName, NotificationManager.IMPORTANCE_DEFAULT)
                )
            }
            val open = if (link != null) Intent(Intent.ACTION_VIEW, Uri.parse(link))
            else Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val pi = PendingIntent.getActivity(
                ctx, id, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, channel)
            else @Suppress("DEPRECATION") Notification.Builder(ctx)
            nm.notify(
                id,
                b.setSmallIcon(R.drawable.ic_stat_fixerror)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setStyle(Notification.BigTextStyle().bigText(text))
                    .setContentIntent(pi)
                    .setAutoCancel(true)
                    .build()
            )
        }
    }
}
