// Запуск ядра отдельным процессом.
//
// Java (ProcessBuilder) закрывает в дочернем процессе все дескрипторы, кроме
// 0–2, а ядру нужен дескриптор TUN от VpnService. Поэтому процесс ядра
// создаём здесь: fork, дескриптор TUN становится 3-м, вывод идёт в журнал,
// остальные дескрипторы закрываются, затем execv. Ядро в процесс приложения
// не загружается.

#include <errno.h>
#include <fcntl.h>
#include <jni.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>

#define TUN_FD_IN_CHILD 3

static void throw_io(JNIEnv *env, const char *msg) {
    jclass cls = (*env)->FindClass(env, "java/io/IOException");
    if (cls != NULL) (*env)->ThrowNew(env, cls, msg);
}

JNIEXPORT jint JNICALL
Java_app_fixerror_client_CoreProcess_nativeStart(JNIEnv *env, jclass clazz, jobjectArray jargv,
                                                 jint tun_fd, jstring jlog) {
    (void) clazz;
    jsize argc = (*env)->GetArrayLength(env, jargv);
    if (argc < 1) {
        throw_io(env, "empty argv");
        return -1;
    }

    // Всё, что требует памяти, готовим до fork: после него можно только
    // async-signal-safe вызовы.
    char **argv = calloc((size_t) argc + 1, sizeof(char *));
    if (argv == NULL) {
        throw_io(env, "out of memory");
        return -1;
    }
    for (jsize i = 0; i < argc; i++) {
        jstring s = (jstring) (*env)->GetObjectArrayElement(env, jargv, i);
        const char *c = (*env)->GetStringUTFChars(env, s, NULL);
        argv[i] = strdup(c);
        (*env)->ReleaseStringUTFChars(env, s, c);
        (*env)->DeleteLocalRef(env, s);
    }

    const char *log_path = (*env)->GetStringUTFChars(env, jlog, NULL);
    int log_fd = open(log_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    (*env)->ReleaseStringUTFChars(env, jlog, log_path);
    int null_fd = open("/dev/null", O_RDONLY | O_CLOEXEC);

    struct rlimit rl;
    int max_fd = 1024;
    if (getrlimit(RLIMIT_NOFILE, &rl) == 0 && rl.rlim_cur != RLIM_INFINITY && rl.rlim_cur < 65536) {
        max_fd = (int) rl.rlim_cur;
    }

    pid_t pid = fork();
    if (pid == 0) {
        // Дочерний процесс. TUN сначала уводим выше 3, чтобы не затереть его
        // при перестановке журнала и stdin.
        int tun = fcntl(tun_fd, F_DUPFD, 10);
        if (tun < 0) _exit(126);
        if (null_fd >= 0) dup2(null_fd, 0);
        if (log_fd >= 0) {
            dup2(log_fd, 1);
            dup2(log_fd, 2);
        }
        if (dup2(tun, TUN_FD_IN_CHILD) < 0) _exit(126);
        for (int fd = TUN_FD_IN_CHILD + 1; fd < max_fd; fd++) close(fd);
        setsid();
        execv(argv[0], argv);
        _exit(127);
    }

    int err = errno;
    if (log_fd >= 0) close(log_fd);
    if (null_fd >= 0) close(null_fd);
    for (jsize i = 0; i < argc; i++) free(argv[i]);
    free(argv);

    if (pid < 0) {
        throw_io(env, strerror(err));
        return -1;
    }
    return (jint) pid;
}

// Ждёт завершения процесса. Возвращает код выхода, а при гибели от сигнала —
// 128 + номер сигнала, как в shell.
JNIEXPORT jint JNICALL
Java_app_fixerror_client_CoreProcess_nativeWait(JNIEnv *env, jclass clazz, jint pid) {
    (void) env;
    (void) clazz;
    int status = 0;
    while (waitpid((pid_t) pid, &status, 0) < 0) {
        if (errno != EINTR) return -1;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}

JNIEXPORT void JNICALL
Java_app_fixerror_client_CoreProcess_nativeSignal(JNIEnv *env, jclass clazz, jint pid, jint sig) {
    (void) env;
    (void) clazz;
    if (pid > 0) kill((pid_t) pid, sig);
}
