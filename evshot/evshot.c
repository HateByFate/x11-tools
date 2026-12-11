/* evshot — Print для скриншота, даже когда открыто меню.
 *
 * Почему не штатный хоткей: GNOME (`gsd-media-keys`) и сам Shell получают
 * клавиши через X. Любое открытое меню — контекстное меню GTK, панель
 * быстрых настроек — держит клавиатуру монопольно (active keyboard grab),
 * и нажатие до обработчика просто не доходит: ни flameshot, ни родной
 * скриншот GNOME не запускаются. Проверено: при открытом меню Print не
 * оставляет ни процесса, ни записи в журнале.
 *
 * evshot читает клавиатуры напрямую через evdev (/dev/input/event*), мимо X,
 * и сам запускает команду. Это тот же уровень, на котором Print Screen
 * работает в Windows (драйверный хук), поэтому меню не мешает.
 *
 * Сборка: cc -O2 -Wall -Wextra -o evshot evshot.c
 * Запуск: evshot [команда...]     (по умолчанию: flameshot gui)
 * Доступ к устройствам: udev-правило с TAG+="uaccess" (см. README.md).
 */

#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <linux/input.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#define MAX_DEVS 32
#define RESCAN_MS 5000   /* как часто искать новые/пропавшие клавиатуры */
#define DEBOUNCE_MS 400  /* одно нажатие может прийти с двух устройств */

typedef struct {
    int fd;
    char path[64];
    char name[128];
} input_dev_t;

static input_dev_t devs[MAX_DEVS];
static int ndevs;
static char command[512] = "flameshot gui";

static long long now_ms(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (long long)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

/* Устройство умеет EV_KEY и знает код KEY_SYSRQ (Print). */
static int is_print_source(int fd)
{
    unsigned long evbits[(EV_MAX + 7) / 8 / sizeof(long) + 1] = { 0 };
    unsigned long keybits[(KEY_MAX + 7) / 8 / sizeof(long) + 1] = { 0 };

    if (ioctl(fd, EVIOCGBIT(0, sizeof(evbits)), evbits) < 0)
        return 0;
    if (!(evbits[0] & (1UL << EV_KEY)))
        return 0;
    if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keybits)), keybits) < 0)
        return 0;
    if (!(keybits[KEY_SYSRQ / (8 * sizeof(long))] &
          (1UL << (KEY_SYSRQ % (8 * sizeof(long))))))
        return 0;
    return 1;
}

static void close_all(void)
{
    for (int i = 0; i < ndevs; i++) {
        if (devs[i].fd >= 0)
            close(devs[i].fd);
    }
    ndevs = 0;
}

/* Перечитать /dev/input. Уже открытые устройства переоткрываются только
 * при исчезновении, иначе событие могло бы потеряться на ровном месте. */
static void rescan(void)
{
    glob_t g;
    input_dev_t next[MAX_DEVS];
    int nnext = 0;
    int before = ndevs;

    if (glob("/dev/input/event*", 0, NULL, &g) != 0) {
        close_all();
        return;
    }

    for (size_t i = 0; i < g.gl_pathc && nnext < MAX_DEVS; i++) {
        const char *path = g.gl_pathv[i];
        int fd = -1;

        for (int k = 0; k < ndevs; k++) {
            if (strcmp(devs[k].path, path) == 0) {
                fd = devs[k].fd;
                break;
            }
        }
        if (fd < 0) {
            fd = open(path, O_RDONLY | O_NONBLOCK);
            if (fd < 0)
                continue;
            if (!is_print_source(fd)) {
                close(fd);
                continue;
            }
        }
        input_dev_t *d = &next[nnext++];
        d->fd = fd;
        snprintf(d->path, sizeof(d->path), "%s", path);
        if (ioctl(fd, EVIOCGNAME(sizeof(d->name) - 1), d->name) < 0)
            snprintf(d->name, sizeof(d->name), "?");
    }
    globfree(&g);

    /* Закрыть то, чего больше нет (или что перестало быть клавиатурой). */
    for (int k = 0; k < ndevs; k++) {
        int keep = 0;
        for (int j = 0; j < nnext; j++) {
            if (next[j].fd == devs[k].fd) {
                keep = 1;
                break;
            }
        }
        if (!keep)
            close(devs[k].fd);
    }

    memcpy(devs, next, sizeof(input_dev_t) * (size_t)nnext);
    ndevs = nnext;

    if (ndevs != before) {
        fprintf(stderr, "evshot: устройств с Print: %d\n", ndevs);
        for (int i = 0; i < ndevs; i++)
            fprintf(stderr, "evshot:   %s (%s)\n", devs[i].path,
                    devs[i].name);
    }
}

/* flameshot уже снимает — второй раз не запускаем. */
static int capture_running(void)
{
    glob_t g;
    int found = 0;

    if (glob("/proc/[0-9]*/cmdline", 0, NULL, &g) != 0)
        return 0;

    for (size_t i = 0; i < g.gl_pathc && !found; i++) {
        char buf[4096];
        int fd = open(g.gl_pathv[i], O_RDONLY);
        if (fd < 0)
            continue;
        ssize_t n = read(fd, buf, sizeof(buf) - 1);
        close(fd);
        if (n <= 0)
            continue;
        buf[n] = '\0';
        for (ssize_t k = 0; k < n; k++) {
            if (buf[k] == '\0')
                buf[k] = ' ';
        }
        if (strstr(buf, "flameshot") && strstr(buf, " gui"))
            found = 1;
    }
    globfree(&g);
    return found;
}

static void trigger(void)
{
    if (capture_running()) {
        fprintf(stderr, "evshot: снимок уже идёт, пропускаю\n");
        return;
    }

    pid_t pid = fork();
    if (pid < 0) {
        fprintf(stderr, "evshot: fork: %s\n", strerror(errno));
        return;
    }
    if (pid == 0) {
        setsid();
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            dup2(devnull, STDOUT_FILENO);
            dup2(devnull, STDERR_FILENO);
            if (devnull > STDERR_FILENO)
                close(devnull);
        }
        execl("/bin/sh", "sh", "-c", command, (char *)NULL);
        _exit(127);
    }
    fprintf(stderr, "evshot: %s\n", command);
}

int main(int argc, char *argv[])
{
    struct pollfd pfd[MAX_DEVS];
    long long last = 0;

    if (argc > 1) {
        command[0] = '\0';
        for (int i = 1; i < argc; i++) {
            strncat(command, argv[i], sizeof(command) - strlen(command) - 2);
            if (i + 1 < argc)
                strncat(command, " ", sizeof(command) - strlen(command) - 1);
        }
    }

    signal(SIGCHLD, SIG_IGN); /* дети не нужны, зомби не плодим */

    /* На Wayland клавиши доставляет compositor: Shell видит Print раньше
     * клиента, и меню хоткей не блокирует. Обход через evdev там не нужен
     * и только дал бы второй снимок. */
    const char *sess = getenv("XDG_SESSION_TYPE");
    if (sess && strcmp(sess, "wayland") == 0) {
        fprintf(stderr,
                "evshot: сессия Wayland — хоткей обрабатывает Shell, выходим\n");
        return 0;
    }

    rescan();

    /* Диагностика: показать устройства и выйти. */
    if (argc == 2 && (!strcmp(argv[1], "-l") || !strcmp(argv[1], "--list"))) {
        for (int i = 0; i < ndevs; i++)
            printf("%s\t%s\n", devs[i].path, devs[i].name);
        return ndevs > 0 ? 0 : 1;
    }

    fprintf(stderr, "evshot: команда: %s\n", command);

    for (;;) {
        for (int i = 0; i < ndevs; i++) {
            pfd[i].fd = devs[i].fd;
            pfd[i].events = POLLIN;
            pfd[i].revents = 0;
        }

        int rc = poll(pfd, (nfds_t)ndevs, RESCAN_MS);
        if (rc < 0) {
            if (errno == EINTR)
                continue;
            fprintf(stderr, "evshot: poll: %s\n", strerror(errno));
            return 1;
        }

        /* Ничего не пришло — проверяем, не подключили ли клавиатуру. */
        if (rc == 0) {
            rescan();
            continue;
        }

        int dead = 0;
        for (int i = 0; i < ndevs; i++) {
            if (!(pfd[i].revents & (POLLIN | POLLERR | POLLHUP)))
                continue;

            struct input_event ev;
            ssize_t n = read(devs[i].fd, &ev, sizeof(ev));
            if (n < 0 && (errno == ENODEV || errno == EIO)) {
                dead = 1; /* устройство выдернули — пересканируем */
                continue;
            }
            if (n != (ssize_t)sizeof(ev))
                continue;

            if (ev.type != EV_KEY || ev.code != KEY_SYSRQ || ev.value != 1)
                continue;

            long long t = now_ms();
            if (t - last < DEBOUNCE_MS)
                continue;
            last = t;
            trigger();
        }
        if (dead)
            rescan();
    }
}
