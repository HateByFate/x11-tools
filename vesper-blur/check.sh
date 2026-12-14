#!/bin/sh
# Проверка расширения vesper-blur: файлы на месте, синтаксис JS, константы
# размытия, расширение включено, после последнего включения в журнале есть
# строки поверхностей и нет ошибок. Код 1 при любом провале.
set -u

UUID=vesper-blur@hatebyfate
DIR=${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$UUID

fail=0
ok()  { printf '  ok   %s\n' "$1"; }
bad() { printf '  FAIL %s\n' "$1"; fail=1; }

# Журнал этого boot читается целиком, но проверки после строки включения
# смотрят только на записи ПОСЛЕ последней «enabled (v=…)»: иначе удачное
# включение прошлой сборки маскирует текущий сбой, а старая ошибка даёт FAIL
# уже после исправления. Граница — сама строка включения, поэтому её ищем по
# всему журналу.
journal_tail() {
    journalctl --user -b -o cat 2>/dev/null | awk '
        index($0, "vesper-blur: enabled (v=") { buf = ""; seen = 1; next }
        { buf = buf $0 "\n" }
        END { if (seen) printf "%s", buf }
    '
}

# Ожидание строки в журнале: enable() в Shell асинхронный, строки появляются не
# мгновенно, и без ожидания `make check-vesper-blur` сразу после включения
# ложно падал бы. Ждём до 5 с с шагом 0.2 с.
# wait_journal — по всему журналу boot (нужно для строки включения),
# wait_tail    — только по записям после последнего включения.
wait_journal() {
    _wait_i=0
    while [ "$_wait_i" -lt 25 ]; do
        journalctl --user -b -o cat 2>/dev/null | grep -q "$1" && return 0
        _wait_i=$((_wait_i + 1))
        sleep 0.2 2>/dev/null || sleep 1
    done
    return 1
}

wait_tail() {
    _wait_i=0
    while [ "$_wait_i" -lt 25 ]; do
        journal_tail | grep -q "$1" && return 0
        _wait_i=$((_wait_i + 1))
        sleep 0.2 2>/dev/null || sleep 1
    done
    return 1
}

echo "== $UUID =="

for f in metadata.json extension.js app.js surfaces.js; do
    if [ -f "$DIR/$f" ]; then
        ok "файл $f на месте"
    else
        bad "нет файла $DIR/$f"
    fi
done

# Размытие должно идти через публичный Shell.BlurEffect, режим BACKGROUND
# (размывается то, что под актором, а не сам актор).
if grep -q 'Shell\.BlurEffect' "$DIR/surfaces.js" 2>/dev/null &&
   grep -q 'Shell\.BlurMode\.BACKGROUND' "$DIR/surfaces.js" 2>/dev/null; then
    ok "размытие через Shell.BlurEffect (режим BACKGROUND)"
else
    bad "surfaces.js: нет Shell.BlurEffect/BlurMode.BACKGROUND"
fi

# Параметры из ТЗ: brightness 0.6, панель 18, поповеры 24.
if grep -q 'BRIGHTNESS = 0\.6' "$DIR/surfaces.js" 2>/dev/null; then
    ok "яркость 0.6"
else
    bad "surfaces.js: BRIGHTNESS не 0.6"
fi

if grep -q 'PANEL_RADIUS = 18' "$DIR/surfaces.js" 2>/dev/null &&
   grep -q 'POPUP_RADIUS = 24' "$DIR/surfaces.js" 2>/dev/null; then
    ok "радиусы: панель 18, поповеры 24"
else
    bad "surfaces.js: радиусы панели/поповеров не совпадают с ТЗ"
fi

# Синтаксис JS: модули расширения — ESM (import, top-level await), поэтому
# node проверяет копии с расширением .mjs. node не обязателен: если его нет,
# проверка пропускается (ошибки всё равно видны в журнале ниже).
if command -v node >/dev/null 2>&1; then
    tmp=$(mktemp -d 2>/dev/null) || tmp=
    if [ -n "$tmp" ] && [ -d "$tmp" ]; then
        for f in extension.js app.js surfaces.js; do
            [ -f "$DIR/$f" ] || continue
            cp "$DIR/$f" "$tmp/$f.mjs"
            if node --check "$tmp/$f.mjs" 2>"$tmp/err"; then
                ok "синтаксис $f"
            else
                bad "синтаксис $f:"
                sed 's/^/       /' "$tmp/err"
            fi
        done
        rm -rf "$tmp"
    else
        printf '  skip синтаксис JS: mktemp не сработал\n'
    fi
else
    printf '  skip синтаксис JS: node не установлен\n'
fi

if gsettings get org.gnome.shell enabled-extensions 2>/dev/null | grep -q "'$UUID'"; then
    ok "расширение включено (enabled-extensions)"
else
    bad "расширение не включено: gnome-extensions enable $UUID"
fi

# disable-user-extensions=true гасит ВСЕ пользовательские расширения, включая
# наше — так делает аварийный org.gnome.Shell-disable-extensions.service.
if [ "$(gsettings get org.gnome.shell disable-user-extensions 2>/dev/null)" = "false" ]; then
    ok "disable-user-extensions=false"
else
    bad "disable-user-extensions=true — пользовательские расширения выключены"
fi

if gsettings get org.gnome.shell disabled-extensions 2>/dev/null | grep -q "'$UUID'"; then
    bad "расширение в disabled-extensions — включение не сработает"
else
    ok "нет в disabled-extensions"
fi

if [ -f "$DIR/metadata.json" ] && grep -q '"48"' "$DIR/metadata.json"; then
    ok "metadata.json заявляет shell-version 48"
else
    bad "metadata.json не заявляет shell-version 48"
fi

# Загрузчик печатает "enabled (v=…)" из app.js. Старый закэшированный модуль
# печатает только "enabled" без версии. Эта строка — граница для остальных
# проверок журнала, поэтому её ищем по всему журналу boot.
if wait_journal 'vesper-blur: enabled (v='; then
    ok "работает новый код (enabled (v=…))"
else
    bad "через 5 с в журнале нет 'enabled (v=…)' — загружен старый код или был перезаход в сессию"
fi

# Дальше — только записи после последнего включения: старые строки прошлой
# загрузки не должны давать ложный ok.
if wait_tail 'vesper-blur: panel: blur on'; then
    ok "панель размыта (panel: blur on)"
else
    bad "через 5 с после включения нет 'panel: blur on' — эффект на Main.panel не встал"
fi

if wait_tail 'vesper-blur: popups: hooked'; then
    ok "поповеры подключены (popups: hooked)"
else
    bad "через 5 с после включения нет 'popups: hooked' — PopupMenu.open/close не обёрнуты"
fi

# dash либо размыт, либо осознанно пропущен при активном dash-to-dock.
if wait_tail 'vesper-blur: dash: \(blur on\|skip\)'; then
    ok "dash: размыт или пропущен из-за dash-to-dock"
else
    bad "через 5 с после включения нет строки про dash"
fi

# Ошибки JS из самого расширения: ловим и наши console.error, и типичные
# провалы импорта/свойств. Только после последнего включения — старая ошибка,
# уже исправленная, FAIL давать не должна.
err=$(journal_tail \
      | grep -E "$UUID|vesper-blur" \
      | grep -E 'TypeError|ReferenceError|SyntaxError|JS ERROR|is not a function|is not a constructor|не загрузился' \
      | tail -n 3)
if [ -n "$err" ]; then
    bad "в журнале ошибки JS из расширения:"
    printf '%s\n' "$err" | sed 's/^/       /'
else
    ok "ошибок JS из расширения в журнале нет"
fi

exit $fail
