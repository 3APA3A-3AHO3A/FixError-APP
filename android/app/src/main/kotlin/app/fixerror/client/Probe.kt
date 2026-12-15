package app.fixerror.client

import android.content.Context
import android.os.ParcelFileDescriptor
import android.util.Log
import java.io.File
import kotlin.concurrent.thread

/**
 * Ядро без VPN — только для проверки пинга, пока VPN выключен. Без TUN и
 * без правил: замер идёт тем же способом, что и при включённом VPN (запрос
 * к адресу проверки через сервер), и одинаково считается для «Напрямую».
 * Своя папка и свой порт управления, к VPN-ядру не прикасается.
 */
object Probe {
    private const val TAG = "FixProbe"

    @Volatile
    var pid = 0
        private set

    /** Завершившиеся и уже ожидавшиеся процессы: их номер мог достаться другому. */
    private val reaped = java.util.Collections.synchronizedSet(HashSet<Int>())

    @Synchronized
    fun start(ctx: Context, home: String, config: String): Int {
        if (pid > 0) return pid
        val exe = File(ctx.applicationInfo.nativeLibraryDir, "libprizrak.so")
        if (!exe.exists()) return 0
        File(home).mkdirs()
        // Запускалке нужен дескриптор на месте TUN: даём /dev/null, TUN в конфиге нет.
        val nul = ParcelFileDescriptor.open(File("/dev/null"), ParcelFileDescriptor.MODE_READ_ONLY)
        val p = try {
            android.system.Os.setenv("TZ", java.util.TimeZone.getDefault().id, true)
            CoreProcess.nativeStart(arrayOf(exe.path, "-d", home, "-f", config), nul.fd, File(home, "core.log").path)
        } catch (e: Exception) {
            Log.w(TAG, "start: ${e.message}")
            0
        } finally {
            nul.close()
        }
        if (p <= 0) return 0
        reaped.remove(p)
        pid = p
        thread(name = "probe-wait", isDaemon = true) {
            val code = CoreProcess.nativeWait(p)
            Log.i(TAG, "probe exited: $code")
            reaped.add(p)
            synchronized(this) { if (pid == p) pid = 0 }
        }
        return p
    }

    @Synchronized
    fun stop() {
        val p = pid
        if (p <= 0) return
        pid = 0
        CoreProcess.nativeSignal(p, CoreProcess.SIGTERM)
        thread(isDaemon = true) {
            Thread.sleep(1500)
            if (!reaped.contains(p)) {
                try { CoreProcess.nativeSignal(p, CoreProcess.SIGKILL) } catch (_: Exception) {}
            }
        }
    }
}
