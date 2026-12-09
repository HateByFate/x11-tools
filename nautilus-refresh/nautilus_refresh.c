/*
 * nautilus_refresh.c — «Обновить» (refresh) для GNOME Files (Nautilus) на X11.
 *
 * Зачем: в Nautilus нет пункта меню «Обновить», как в Проводнике Windows —
 * есть только сочетание Ctrl+R. Пункт в контекстное меню добавляет расширение
 * nautilus-python (nautilus_refresh.py, рядом в этом каталоге), а само нажатие
 * Ctrl+R делает этот бинарник: расширения Nautilus 4.x не имеют доступа
 * к внутреннему «перечитать каталог», зато в X11 можно нажать клавишу за окно.
 *
 * Как работает:
 *   1. Целевое окно — активное (_NET_ACTIVE_WINDOW). Если активное окно не
 *      Nautilus — берём окно под указателем (правый клик всегда внутри папки).
 *   2. Проверяем WM_CLASS найденного окна. Не Nautilus — выходим с ошибкой,
 *      не печатая ни одной клавиши: чужие приложения не трогаем.
 *   3. Окну ставится ввод-фокус, затем через XTest нажимается Ctrl+R
 *      (нажатие Ctrl → нажатие R → пауза → отпускание R → отпускание Ctrl).
 *
 * Сборка:  gcc -O2 -Wall -Wextra -DVERSION=\"0.1.0\" -o nautilus-refresh nautilus_refresh.c -lX11 -ldl
 * Запуск:  ./nautilus-refresh [-v] [-V]
 * Коды:    0 — Ctrl+R отправлен, 1 — не удалось (нет дисплея/XTest/окна Nautilus).
 */

#define _GNU_SOURCE
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <X11/keysym.h>
#include <dlfcn.h>
#include <getopt.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>
#include <unistd.h>

#ifndef VERSION
#define VERSION "0.1.0"
#endif

#define MAX_TREE_DEPTH 16
#define KEY_DELAY_MS   15   /* пауза между нажатием и отпусканием R */

/* XTest подключаем через dlopen: в Debian-пакете libxtst6 нет заголовков,
 * а тащить libxtst-dev ради одной функции не хочется. */
typedef Bool (*fake_key_fn)(Display *, unsigned int, Bool, unsigned long);

static Display *dpy;
static Window   root;
static int      verbose;
static int      focus_error;

static int on_x_error(Display *d, XErrorEvent *e)
{
    (void)d;
    (void)e;
    focus_error = 1;   /* интересует только неудача XSetInputFocus */
    return 0;
}

static void sleep_ms(long ms)
{
    struct timespec ts = { ms / 1000, (ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

/* Самое глубокое окно под указателем (без ухода в чужие иерархии). */
static Window pointer_window(void)
{
    Window cur = root, child, root_ret;
    int rx, ry, wx, wy;
    unsigned int mask;

    for (int i = 0; i < MAX_TREE_DEPTH; i++) {
        if (!XQueryPointer(dpy, cur, &root_ret, &child, &rx, &ry, &wx, &wy, &mask))
            break;
        if (child == None)
            break;
        cur = child;
    }
    return cur;
}

/* Поднимаемся до окна, чей родитель — корень: у Nautilus WM_CLASS висит там. */
static Window toplevel_window(Window w)
{
    for (int i = 0; i < MAX_TREE_DEPTH && w != None && w != root; i++) {
        Window root_ret, parent, *kids = NULL;
        unsigned int nkids = 0;

        if (!XQueryTree(dpy, w, &root_ret, &parent, &kids, &nkids))
            return None;
        if (kids)
            XFree(kids);
        if (parent == None || parent == root)
            return w;
        w = parent;
    }
    return None;
}

/* WM_CLASS современного Nautilus — org.gnome.Nautilus / Org.gnome.Nautilus,
 * но старые версии и сборки пишут просто nautilus. */
static int class_is_nautilus(const char *s)
{
    return s && (strcasecmp(s, "org.gnome.Nautilus") == 0 ||
                 strcasecmp(s, "nautilus") == 0);
}

static int is_nautilus(Window w)
{
    XClassHint hint;
    int ok;

    if (w == None || !XGetClassHint(dpy, w, &hint))
        return 0;

    ok = class_is_nautilus(hint.res_name) || class_is_nautilus(hint.res_class);
    if (hint.res_name)
        XFree(hint.res_name);
    if (hint.res_class)
        XFree(hint.res_class);
    return ok;
}

static Window active_window(void)
{
    Atom a_active = XInternAtom(dpy, "_NET_ACTIVE_WINDOW", False);
    Atom type;
    int fmt;
    unsigned long n, after;
    unsigned char *data = NULL;
    Window w = None;

    if (XGetWindowProperty(dpy, root, a_active, 0, 1, False, XA_WINDOW,
                           &type, &fmt, &n, &after, &data) == Success && data) {
        if (n == 1 && fmt == 32)
            w = *(Window *)data;
        XFree(data);
    }
    return w;
}

int main(int argc, char **argv)
{
    static struct option longopts[] = {
        {"verbose", no_argument, NULL, 'v'},
        {"version", no_argument, NULL, 'V'},
        {0, 0, 0, 0},
    };
    void *lib;
    fake_key_fn fake_key = NULL;
    Window active, target = None;
    XWindowAttributes attr;
    KeyCode ctrl, key_r;
    int opt;

    while ((opt = getopt_long(argc, argv, "vVh", longopts, NULL)) != -1) {
        switch (opt) {
        case 'v': verbose = 1; break;
        case 'V': printf("nautilus-refresh %s\n", VERSION); return 0;
        case 0:   printf("nautilus-refresh %s\n", VERSION); return 0; /* --version */
        default:
            fprintf(stderr,
                    "usage: %s [-v] [-V]\n"
                    "  Нажимает Ctrl+R в окне Nautilus — «обновить» содержимое папки.\n"
                    "  -v, --verbose  писать в stderr, какое окно найдено\n"
                    "  -V, --version  версия x11-tools\n",
                    argv[0]);
            return opt == 'h' ? 0 : 2;
        }
    }

    dpy = XOpenDisplay(NULL);
    if (!dpy) {
        fprintf(stderr, "nautilus-refresh: не удалось открыть X-дисплей (DISPLAY=%s)\n",
                getenv("DISPLAY") ? getenv("DISPLAY") : "?");
        return 1;
    }
    root = DefaultRootWindow(dpy);

    lib = dlopen("libXtst.so.6", RTLD_NOW);
    if (lib)
        *(void **)&fake_key = dlsym(lib, "XTestFakeKeyEvent");
    if (!fake_key) {
        fprintf(stderr, "nautilus-refresh: libXtst недоступна, Ctrl+R не отправить\n");
        return 1;
    }

    XSetErrorHandler(on_x_error);

    /* 1. Активное окно, иначе — окно под указателем. */
    active = active_window();
    if (is_nautilus(active))
        target = active;
    if (target == None) {
        Window tl = toplevel_window(pointer_window());
        if (is_nautilus(tl))
            target = tl;
    }
    if (target == None) {
        fprintf(stderr, "nautilus-refresh: в фокусе и под указателем не Nautilus — "
                        "клавиши не нажимаю\n");
        return 1;
    }
    if (verbose)
        fprintf(stderr, "nautilus-refresh: окно 0x%lx\n", (unsigned long)target);

    if (!XGetWindowAttributes(dpy, target, &attr) || attr.map_state != IsViewable) {
        fprintf(stderr, "nautilus-refresh: окно Nautilus не отображается\n");
        return 1;
    }

    ctrl  = XKeysymToKeycode(dpy, XK_Control_L);
    key_r = XKeysymToKeycode(dpy, XK_r);
    if (!ctrl || !key_r) {
        fprintf(stderr, "nautilus-refresh: в раскладке нет Control_L/R\n");
        return 1;
    }

    /* 2. Фокус — целевому окну, чтобы клавиша гарантированно попала в него. */
    XSetInputFocus(dpy, target, RevertToParent, CurrentTime);
    XSync(dpy, False);
    if (focus_error) {
        fprintf(stderr, "nautilus-refresh: не удалось перевести фокус на окно Nautilus\n");
        return 1;
    }

    /* 3. Ctrl+R. */
    fake_key(dpy, ctrl, True, CurrentTime);
    fake_key(dpy, key_r, True, CurrentTime);
    XSync(dpy, False);
    sleep_ms(KEY_DELAY_MS);
    fake_key(dpy, key_r, False, CurrentTime);
    fake_key(dpy, ctrl, False, CurrentTime);
    XSync(dpy, False);

    if (verbose)
        fprintf(stderr, "nautilus-refresh: Ctrl+R отправлен\n");

    XCloseDisplay(dpy);
    return 0;
}
