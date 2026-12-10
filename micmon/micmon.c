/*
 * micmon.c — прослушивание микрофона: loopback «микрофон → выход» одной командой.
 *
 * Зачем: в Настройках GNOME 48 панель звука одна (cc-sound-panel), отдельной
 * «Вход» с пунктом «прослушивать» нет. Утилита грузит в PipeWire/PulseAudio
 * module-loopback с маркером mic-monitor, умеет выгружать и проверять его —
 * её же вызывает патченная панель «Звук» (gnome-control-center-custom).
 *
 * Запуск:
 *   micmon on [--source=ИМЯ] [--sink=ИМЯ] [--latency=МС]
 *   micmon off
 *   micmon toggle
 *   micmon status [-q]
 *
 * Коды возврата: on/toggle/off — 0 при успехе; status — 0 «включено»,
 * 1 «выключено» или ошибка.
 *
 * Сборка: gcc -O2 -Wall -Wextra -o micmon micmon.c -lpulse
 */

#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include <pulse/pulseaudio.h>

/* По этому маркеру находим «свои» loopback-модули: чужие не трогаем. */
#define MARKER          "mic-monitor"
#define DEFAULT_LATENCY 50      /* мс; меньше — щелчки, больше — заметная задержка */
#define CONNECT_TIMEOUT 5       /* секунд на подключение и на каждую операцию */

static int quiet;

/* Спим микросекунды: usleep под _POSIX_C_SOURCE не объявлен, nanosleep — да. */
static void sleep_us (long usec)
{
    struct timespec ts = { usec / 1000000, (usec % 1000000) * 1000 };

    nanosleep (&ts, NULL);
}

struct op
{
    pa_mainloop *ml;
    pa_context  *ctx;

    int       done;
    int       ok;
    int       found;
    uint32_t  index;

    /* список индексов, собранный из pa_context_get_module_info_list */
    uint32_t *ids;
    size_t    n_ids;
    size_t    cap_ids;

    /* устройства по умолчанию, собранные из pa_context_get_server_info */
    char *def_source;
    char *def_sink;
};

static int wait_done (struct op *op)
{
    int ret = 0;
    struct timespec t0, now;

    clock_gettime (CLOCK_MONOTONIC, &t0);
    while (!op->done)
    {
        if (pa_mainloop_iterate (op->ml, 0, &ret) < 0)
            return -1;

        clock_gettime (CLOCK_MONOTONIC, &now);
        if ((now.tv_sec - t0.tv_sec) * 1000000 +
            (now.tv_nsec - t0.tv_nsec) / 1000 > CONNECT_TIMEOUT * 1000000)
        {
            fprintf (stderr, "micmon: таймаут ожидания ответа PulseAudio/PipeWire\n");
            return -1;
        }
        sleep_us (1000);
    }
    return 0;
}

static int op_connect (struct op *op)
{
    int ret = 0;
    struct timespec t0, now;

    op->ml = pa_mainloop_new ();
    if (!op->ml)
    {
        fprintf (stderr, "micmon: не удалось создать mainloop\n");
        return -1;
    }

    op->ctx = pa_context_new (pa_mainloop_get_api (op->ml), "micmon");
    if (!op->ctx)
    {
        fprintf (stderr, "micmon: не удалось создать контекст\n");
        return -1;
    }

    if (pa_context_connect (op->ctx, NULL, PA_CONTEXT_NOFLAGS, NULL) < 0)
    {
        fprintf (stderr, "micmon: подключение: %s\n",
                 pa_strerror (pa_context_errno (op->ctx)));
        return -1;
    }

    clock_gettime (CLOCK_MONOTONIC, &t0);
    for (;;)
    {
        pa_context_state_t state = pa_context_get_state (op->ctx);

        if (state == PA_CONTEXT_READY)
            return 0;
        if (!PA_CONTEXT_IS_GOOD (state))
        {
            fprintf (stderr, "micmon: %s\n", pa_strerror (pa_context_errno (op->ctx)));
            return -1;
        }

        if (pa_mainloop_iterate (op->ml, 0, &ret) < 0)
            return -1;

        clock_gettime (CLOCK_MONOTONIC, &now);
        if ((now.tv_sec - t0.tv_sec) * 1000000 +
            (now.tv_nsec - t0.tv_nsec) / 1000 > CONNECT_TIMEOUT * 1000000)
        {
            fprintf (stderr, "micmon: таймаут подключения к PulseAudio/PipeWire\n");
            return -1;
        }
        sleep_us (1000);
    }
}

static void op_disconnect (struct op *op)
{
    if (op->ctx)
    {
        pa_context_disconnect (op->ctx);
        pa_context_unref (op->ctx);
        op->ctx = NULL;
    }
    if (op->ml)
    {
        pa_mainloop_free (op->ml);
        op->ml = NULL;
    }
    free (op->ids);
    op->ids = NULL;
    op->n_ids = op->cap_ids = 0;
    free (op->def_source);
    free (op->def_sink);
    op->def_source = op->def_sink = NULL;
}

static int is_our_module (const pa_module_info *info)
{
    return info->name != NULL &&
           strcmp (info->name, "module-loopback") == 0 &&
           info->argument != NULL &&
           strstr (info->argument, MARKER) != NULL;
}

/* ---- сервер: имена устройств по умолчанию ---- */

static void server_info_cb (pa_context *ctx, const pa_server_info *info, void *userdata)
{
    struct op *op = userdata;
    (void) ctx;

    op->done = 1;
    if (info == NULL)
        return;

    if (info->default_source_name && info->default_source_name[0])
        op->def_source = strdup (info->default_source_name);
    if (info->default_sink_name && info->default_sink_name[0])
        op->def_sink = strdup (info->default_sink_name);
}

static int get_defaults (struct op *op)
{
    op->done = 0;
    if (!pa_context_get_server_info (op->ctx, server_info_cb, op) ||
        wait_done (op) < 0)
        return -1;
    return 0;
}

/* ---- поиск и выгрузка наших модулей ---- */

static void module_list_cb (pa_context *ctx, const pa_module_info *info,
                            int eol, void *userdata)
{
    struct op *op = userdata;
    (void) ctx;

    if (eol)
    {
        op->done = 1;
        return;
    }
    if (!is_our_module (info))
        return;

    op->found = 1;
    if (op->n_ids == op->cap_ids)
    {
        size_t cap = op->cap_ids ? op->cap_ids * 2 : 8;
        uint32_t *ids = realloc (op->ids, cap * sizeof (*ids));

        if (!ids)
            return;                     /* пропускаем: лучше не выгрузить, чем упасть */
        op->ids = ids;
        op->cap_ids = cap;
    }
    op->ids[op->n_ids++] = info->index;
}

static int list_our_modules (struct op *op)
{
    op->done = 0;
    op->found = 0;
    op->n_ids = 0;

    if (!pa_context_get_module_info_list (op->ctx, module_list_cb, op))
        return -1;
    return wait_done (op);
}

static void unload_cb (pa_context *ctx, int success, void *userdata)
{
    struct op *op = userdata;
    (void) ctx;

    op->done = 1;
    op->ok = success;
}

static int unload_all (struct op *op)
{
    int rc = 0;

    if (list_our_modules (op) < 0)
        return -1;

    for (size_t i = 0; i < op->n_ids; i++)
    {
        op->done = 0;
        op->ok = 0;
        if (!pa_context_unload_module (op->ctx, op->ids[i], unload_cb, op) ||
            wait_done (op) < 0 || !op->ok)
        {
            fprintf (stderr, "micmon: не удалось выгрузить модуль %u\n", op->ids[i]);
            rc = -1;
        }
    }
    return rc;
}

/* ---- загрузка loopback ---- */

static void load_cb (pa_context *ctx, uint32_t index, void *userdata)
{
    struct op *op = userdata;
    (void) ctx;

    op->done = 1;
    op->ok = (index != PA_INVALID_INDEX);
    op->index = index;
}

static int load_loopback (struct op *op, const char *source, const char *sink,
                         int latency)
{
    char args[1024];
    size_t len = 0;

    args[0] = '\0';
    if (source && source[0])
        len += (size_t) snprintf (args + len, sizeof (args) - len,
                                  "source=%s ", source);
    if (sink && sink[0])
        len += (size_t) snprintf (args + len, sizeof (args) - len,
                                  "sink=%s ", sink);
    snprintf (args + len, sizeof (args) - len,
              "source_output_name=%s sink_input_name=%s latency_msec=%d",
              MARKER, MARKER, latency);

    op->done = 0;
    op->ok = 0;
    op->index = PA_INVALID_INDEX;

    if (!pa_context_load_module (op->ctx, "module-loopback", args,
                                 load_cb, op) ||
        wait_done (op) < 0)
        return -1;

    if (!op->ok)
    {
        fprintf (stderr, "micmon: сервер отказал в загрузке module-loopback "
                         "(аргументы: %s)\n", args);
        return -1;
    }
    return 0;
}

/* ---- команды ---- */

static int cmd_on (const char *opt_source, const char *opt_sink, int latency)
{
    struct op op = { 0 };
    int rc = -1;

    if (op_connect (&op) < 0)
        goto out;

    if (list_our_modules (&op) < 0)
        goto out;

    if (op.found)
    {
        /* уже включено: не плодим второй loopback */
        if (!quiet)
            printf ("%u\n", op.ids[0]);
        rc = 0;
        goto out;
    }

    if (get_defaults (&op) < 0)
        goto out;

    if (load_loopback (&op, opt_source ? opt_source : op.def_source,
                       opt_sink ? opt_sink : op.def_sink, latency) < 0)
        goto out;

    if (!quiet)
        printf ("%u\n", op.index);
    rc = 0;

out:
    op_disconnect (&op);
    return rc;
}

static int cmd_off (void)
{
    struct op op = { 0 };
    int rc = -1;

    if (op_connect (&op) < 0)
        goto out;

    rc = unload_all (&op);

out:
    op_disconnect (&op);
    return rc;
}

static int cmd_status (void)
{
    struct op op = { 0 };
    int rc = 1;

    if (op_connect (&op) < 0)
        goto out;

    if (list_our_modules (&op) < 0)
        goto out;

    rc = op.found ? 0 : 1;
    if (!quiet)
        printf ("%s\n", op.found ? "on" : "off");

out:
    op_disconnect (&op);
    return rc;
}

static void usage (void)
{
    fprintf (stderr,
             "micmon — прослушивание микрофона (loopback «вход → выход»)\n"
             "Использование: micmon on|off|toggle|status [параметры]\n"
             "  --source=ИМЯ    источник (по умолчанию — вход по умолчанию)\n"
             "  --sink=ИМЯ      выход (по умолчанию — выход по умолчанию)\n"
             "  --latency=МС    задержка loopback, по умолчанию %d\n"
             "  -q, --quiet     без вывода\n",
             DEFAULT_LATENCY);
}

int main (int argc, char **argv)
{
    const char *cmd = NULL;
    const char *opt_source = NULL;
    const char *opt_sink = NULL;
    int latency = DEFAULT_LATENCY;

    for (int i = 1; i < argc; i++)
    {
        const char *arg = argv[i];

        if (strcmp (arg, "-q") == 0 || strcmp (arg, "--quiet") == 0)
            quiet = 1;
        else if (strncmp (arg, "--source=", 9) == 0)
            opt_source = arg + 9;
        else if (strncmp (arg, "--sink=", 7) == 0)
            opt_sink = arg + 7;
        else if (strncmp (arg, "--latency=", 10) == 0)
        {
            char *end = NULL;
            long v = strtol (arg + 10, &end, 10);

            if (!end || *end || v < 1 || v > 5000)
            {
                fprintf (stderr, "micmon: неверная задержка: %s\n", arg + 10);
                return 1;
            }
            latency = (int) v;
        }
        else if (strcmp (arg, "-h") == 0 || strcmp (arg, "--help") == 0)
        {
            usage ();
            return 0;
        }
        else if (arg[0] == '-')
        {
            fprintf (stderr, "micmon: неизвестный параметр: %s\n", arg);
            return 1;
        }
        else if (!cmd)
            cmd = arg;
        else
        {
            fprintf (stderr, "micmon: лишний аргумент: %s\n", arg);
            return 1;
        }
    }

    if (!cmd)
    {
        usage ();
        return 1;
    }

    if (strcmp (cmd, "on") == 0)
        return cmd_on (opt_source, opt_sink, latency) == 0 ? 0 : 1;
    if (strcmp (cmd, "off") == 0)
        return cmd_off () == 0 ? 0 : 1;
    if (strcmp (cmd, "status") == 0)
        return cmd_status ();
    if (strcmp (cmd, "toggle") == 0)
    {
        int was_quiet = quiet;
        int active;

        quiet = 1;
        active = cmd_status () == 0;
        quiet = was_quiet;

        return active ? (cmd_off () == 0 ? 0 : 1)
                      : (cmd_on (opt_source, opt_sink, latency) == 0 ? 0 : 1);
    }

    fprintf (stderr, "micmon: неизвестная команда: %s\n", cmd);
    usage ();
    return 1;
}
