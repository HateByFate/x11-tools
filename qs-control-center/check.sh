#!/bin/sh
# Проверка расширения qs-control-center: файлы на месте, расширение включено,
# пользовательские расширения не отключены глобально, в журнале нет ошибок JS
# из него. Код 1 при любом провале.
set -u

UUID=qs-control-center@hatebyfate
DIR=${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$UUID

fail=0
ok()  { printf '  ok   %s\n' "$1"; }
bad() { printf '  FAIL %s\n' "$1"; fail=1; }

echo "== $UUID =="

for f in metadata.json extension.js app.js layout.js stylesheet.css; do
    if [ -f "$DIR/$f" ]; then
        ok "файл $f на месте"
    else
        bad "нет файла $DIR/$f"
    fi
done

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
if journalctl --user -b -o cat 2>/dev/null | grep -q 'qs-control-center: enabled (v='; then
    ok "работает новый загрузчик (enabled (v=…))"
else
    bad "в журнале нет 'enabled (v=…)' — загружен старый код, нужен перезаход в сессию"
fi

if journalctl --user -b -o cat 2>/dev/null | grep -q 'qs-control-center: arrange'; then
    ok "раскладка применилась (arrange)"
else
    bad "в журнале нет 'arrange' — сетка не перестроена"
fi

err=$(journalctl --user -b -o cat 2>/dev/null \
      | grep -E "$UUID|qs-control-center" \
      | grep -E 'TypeError|ReferenceError|SyntaxError|JS ERROR|is not a function' \
      | tail -n 3)
if [ -n "$err" ]; then
    bad "в журнале ошибки JS из расширения:"
    printf '%s\n' "$err" | sed 's/^/       /'
else
    ok "ошибок JS из расширения в журнале нет"
fi

exit $fail
