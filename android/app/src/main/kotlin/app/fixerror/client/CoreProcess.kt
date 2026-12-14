package app.fixerror.client

/**
 * Процесс ядра. Ядро — отдельная программа (libprizrak.so из nativeLibraryDir),
 * в процесс приложения оно не загружается; см. launcher.c.
 */
object CoreProcess {
    init {
        System.loadLibrary("fxlaunch")
    }

    /** Запускает ядро; дескриптор TUN в нём будет номером 3. Возвращает pid. */
    @JvmStatic external fun nativeStart(argv: Array<String>, tunFd: Int, logPath: String): Int

    /** Ждёт завершения: код выхода или 128 + сигнал. */
    @JvmStatic external fun nativeWait(pid: Int): Int

    @JvmStatic external fun nativeSignal(pid: Int, signal: Int)

    const val SIGKILL = 9
    const val SIGTERM = 15
}
