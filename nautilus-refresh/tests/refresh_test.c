/*
 * refresh_test.c — автотест nautilus-refresh (нужен запущенный X-сервер).
 *
 * Что проверяет:
 *   1. Окно с WM_CLASS как у Nautilus получает настоящий Ctrl+R (нажатие R
 *      с зажатым Control), когда указатель находится над ним.
 *   2. Окно с чужим WM_CLASS не получает ничего, а бинарник выходит с кодом 1
 *      (в чужое приложение клавиши не печатаем).
 *   3. `-V` печатает версию и выходит с кодом 0.
 *
 * Запуск: refresh_test /путь/к/nautilus-refresh
 */

#define _GNU_SOURCE
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define WIN_W 320
#define WIN_H 200

static Display *dpy;
static Window   win;
static int      failures;

static void check(int ok, const char *what)
{
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok)
        failures++;
}

static void set_class(const char *name, const char *klass)
{
    XClassHint hint = { (char *)name, (char *)klass };

    XSetClassHint(dpy, win, &hint);
    XSync(dpy, False);
}

/* Дренируем очередь событий, оставляя только интересующие нас KeyPress. */
static int pending_ctrl_r(void)
{
    int found = 0;
    KeyCode key_r = XKeysymToKeycode(dpy, XK_r);

    while (XPending(dpy)) {
        XEvent ev;

        XNextEvent(dpy, &ev);
        if (ev.type == KeyPress && ev.xkey.keycode == key_r &&
            (ev.xkey.state & ControlMask))
            found = 1;
    }
    return found;
}

/* Запускает утилиту, собирает её вывод, возвращает код выхода. */
static int run_tool(const char *tool, const char *arg, char *out, size_t outlen)
{
    int pipefd[2];
    ssize_t n;
    int status = -1;
    pid_t pid;

    out[0] = '\0';
    if (pipe(pipefd) != 0)
        return -1;

    pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }
    if (pid == 0) {
        dup2(pipefd[1], STDOUT_FILENO);
        dup2(pipefd[1], STDERR_FILENO);
        close(pipefd[0]);
        close(pipefd[1]);
        if (arg)
            execl(tool, tool, arg, (char *)NULL);
        else
            execl(tool, tool, (char *)NULL);
        _exit(127);
    }

    close(pipefd[1]);
    n = read(pipefd[0], out, outlen - 1);
    out[n > 0 ? (size_t)n : 0] = '\0';
    close(pipefd[0]);

    if (waitpid(pid, &status, 0) < 0)
        return -1;
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

int main(int argc, char **argv)
{
    const char *tool;
    int screen, rc;
    char out[4096];

    if (argc < 2) {
        fprintf(stderr, "usage: %s /path/to/nautilus-refresh\n", argv[0]);
        return 2;
    }
    tool = argv[1];

    dpy = XOpenDisplay(NULL);
    if (!dpy) {
        fprintf(stderr, "refresh_test: нет X-дисплея (DISPLAY=?) — тест пропущен\n");
        return 2;
    }
    screen = DefaultScreen(dpy);

    win = XCreateSimpleWindow(dpy, RootWindow(dpy, screen), 40, 40, WIN_W, WIN_H, 0,
                              BlackPixel(dpy, screen), WhitePixel(dpy, screen));
    XSelectInput(dpy, win, KeyPressMask | KeyReleaseMask);
    XStoreName(dpy, win, "nautilus-refresh-test");
    set_class("org.gnome.Nautilus", "Org.gnome.Nautilus");
    XMapWindow(dpy, win);
    XSync(dpy, False);
    usleep(200000);

    /* Окно поверх остальных, указатель — в его центр: бинарник ищет окно
     * под указателем, если активным окном оказался не Nautilus. */
    XRaiseWindow(dpy, win);
    XSync(dpy, False);
    usleep(100000);
    XWarpPointer(dpy, None, win, 0, 0, 0, 0, WIN_W / 2, WIN_H / 2);
    XSetInputFocus(dpy, win, RevertToParent, CurrentTime);
    XSync(dpy, False);
    usleep(100000);

    /* 1. Окно как у Nautilus — ждём Ctrl+R. */
    pending_ctrl_r();
    rc = run_tool(tool, NULL, out, sizeof out);
    check(rc == 0, "класс Nautilus: бинарник вышел с кодом 0");
    check(pending_ctrl_r(), "класс Nautilus: окно получило Ctrl+R");

    /* 2. Чужое окно — клавиши не нажимаются. */
    set_class("SomeOtherApp", "NotNautilus");
    XSync(dpy, False);
    pending_ctrl_r();
    rc = run_tool(tool, NULL, out, sizeof out);
    check(rc == 1, "чужое окно: бинарник вышел с кодом 1");
    check(!pending_ctrl_r(), "чужое окно: никаких клавиш не отправлено");
    check(strstr(out, "Nautilus") != NULL,
          "чужое окно: в stderr объяснено, что окно не Nautilus");

    /* 3. Версия. */
    rc = run_tool(tool, "-V", out, sizeof out);
    check(rc == 0 && strstr(out, "nautilus-refresh") != NULL,
          "-V печатает версию");

    XDestroyWindow(dpy, win);
    XCloseDisplay(dpy);

    if (failures) {
        printf("провалено проверок: %d\n", failures);
        return 1;
    }
    printf("все проверки прошли\n");
    return 0;
}
