#!/bin/sh
# Проверка расширения qs-control-center: файлы на месте, синтаксис JS,
# расширение включено, пользовательские расширения не отключены глобально,
# в журнале нет ошибок JS из него. Код 1 при любом провале.
set -u

UUID=qs-control-center@hatebyfate
DIR=${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$UUID

fail=0
ok()  { printf '  ok   %s\n' "$1"; }
bad() { printf '  FAIL %s\n' "$1"; fail=1; }

# Ожидание строки в журнале. enable() в Shell асинхронный: после
# `gnome-extensions enable` строки `enabled (v=…)`, `arrange …`, `power(…)`
# появляются не мгновенно, и без ожидания `make check-qs` сразу после
# включения ложно падал бы. Ждём до 5 с с шагом 0.2 с.
wait_journal() {
    _wait_i=0
    while [ "$_wait_i" -lt 25 ]; do
        if journalctl --user -b -o cat 2>/dev/null | grep -q "$1"; then
            return 0
        fi
        _wait_i=$((_wait_i + 1))
        sleep 0.2 2>/dev/null || sleep 1
    done
    return 1
}

echo "== $UUID =="

for f in metadata.json extension.js app.js layout.js media.js stylesheet.css; do
    if [ -f "$DIR/$f" ]; then
        ok "файл $f на месте"
    else
        bad "нет файла $DIR/$f"
    fi
done

# Новый код этапа C: если в app.js нет медиа-тайла, значит установлена
# прошлая версия (make install-qs) — медиа работать не будет.
if grep -q 'CcMediaTile' "$DIR/app.js" 2>/dev/null &&
   grep -q 'CcMediaTile' "$DIR/media.js" 2>/dev/null; then
    ok "медиа-тайл подключён (CcMediaTile в app.js и media.js)"
else
    bad "нет CcMediaTile в app.js/media.js — установлен старый код: make install-qs"
fi

# Задача 39: кнопки медиа-тайла — кружки 36 px (значок 20 px + padding 8 px),
# play — янтарный круг с тёмным глифом, а не янтарный значок.
if grep -q 'icon-size: 20px' "$DIR/stylesheet.css" 2>/dev/null &&
   grep -q 'cc-media-play' "$DIR/stylesheet.css" 2>/dev/null &&
   grep -q '#ffc799' "$DIR/stylesheet.css" 2>/dev/null; then
    ok "медиа-кнопки 20 px, play — янтарный круг"
else
    bad "stylesheet.css: нет кнопок 20 px / янтарного круга play"
fi

# Синтаксис JS: модули расширения — ESM (import, top-level await), поэтому
# node проверяет копии с расширением .mjs. node не обязателен: если его нет,
# проверка пропускается (ошибки всё равно видны в журнале ниже).
if command -v node >/dev/null 2>&1; then
    tmp=$(mktemp -d 2>/dev/null) || tmp=
    if [ -n "$tmp" ] && [ -d "$tmp" ]; then
        for f in extension.js app.js layout.js media.js; do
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

# Задача 30 (мокап qs-glass v3): «Режим питания» убран из ORDER/FULL_WIDTH,
# а сама плитка скрыта в _decorate()/_hideItem(); в сетке её быть не должно.
if sed -n '/const ORDER = \[/,/^\];/p' "$DIR/app.js" 2>/dev/null \
        | grep -q "'power'"; then
    bad "power всё ещё в ORDER — плитка «Режим питания» попадёт в сетку"
else
    ok "power убран из ORDER (мокап qs-glass v3)"
fi

if grep -q '_hideItem' "$DIR/app.js" 2>/dev/null; then
    ok "плитка power скрывается (_hideItem)"
else
    bad "нет _hideItem — «Режим питания» не скрыт"
fi

# Задача 30: шапка по мокапу — свой виджет cc-header в сетке.
if grep -q 'cc-header' "$DIR/app.js" 2>/dev/null &&
   grep -q 'cc-header' "$DIR/stylesheet.css" 2>/dev/null; then
    ok "шапка cc-header (app.js + stylesheet.css)"
else
    bad "нет шапки cc-header"
fi

if grep -q 'item\._ccKind = this\._classify(item)' "$DIR/app.js" 2>/dev/null; then
    ok "вид плитки пересчитывается на каждом arrange"
else
    bad "вид плитки кэшируется (нет пересчёта _ccKind) — плитки уедут в other"
fi

# Задача 39: если полноширинная плитка не влезла в текущий ряд, layout.js
# подставляет в свободную ячейку следующую полуширинную плитку (_gapFiller),
# а не оставляет дыру.
if grep -q '_gapFiller' "$DIR/layout.js" 2>/dev/null; then
    ok "сетка заполняет свободную ячейку полуширинной плиткой"
else
    bad "layout.js: нет заполнения зазора (_gapFiller) — дыры в сетке"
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

# Загрузчик печатает "enabled (v=…)", app.js — "arrange N items". Старый
# закэшированный модуль печатает только "enabled" без версии.
if wait_journal 'qs-control-center: enabled (v='; then
    ok "работает новый загрузчик (enabled (v=…))"
else
    bad "через 5 с в журнале нет 'enabled (v=…)' — загружен старый код, нужен перезаход в сессию"
fi

if wait_journal 'qs-control-center: arrange'; then
    ok "раскладка применилась (arrange)"
else
    bad "через 5 с в журнале нет 'arrange' — сетка не перестроена"
fi

# Признак нового редизайна: в строке arrange есть шапка и своя плитка DND.
if wait_journal 'qs-control-center: arrange.*header('; then
    ok "шапка и новые плитки в раскладке (журнал arrange)"
else
    bad "через 5 с в журнале arrange нет header( — старый код или шапка не добавилась"
fi

if wait_journal 'qs-control-center: arrange.*dnd('; then
    ok "плитка «Не беспокоить» в раскладке (журнал arrange)"
else
    bad "через 5 с в журнале arrange нет dnd( — CcDndToggle не добавлен"
fi

# Источник MPRIS создаётся при каждом включении; строка есть и без игрока.
if wait_journal 'qs-control-center: media ready'; then
    ok "медиа-источник создан (media ready)"
else
    bad "через 5 с в журнале нет 'media ready' — MprisSource не создался или старый код"
fi

err=$(journalctl --user -b -o cat 2>/dev/null \
      | grep -E "$UUID|qs-control-center" \
      | grep -E 'TypeError|ReferenceError|SyntaxError|JS ERROR|is not a function|media\.js не загрузился' \
      | tail -n 3)
if [ -n "$err" ]; then
    bad "в журнале ошибки JS из расширения:"
    printf '%s\n' "$err" | sed 's/^/       /'
else
    ok "ошибок JS из расширения в журнале нет"
fi

exit $fail
