#!/bin/sh
# Проверка расширения qs-control-center: файлы на месте, расширение включено,
# в журнале Shell нет ошибок JS из него. Код 1 при любом провале.
set -u

UUID=qs-control-center@hatebyfate
DIR=${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$UUID

fail=0
ok()  { printf '  ok   %s\n' "$1"; }
bad() { printf '  FAIL %s\n' "$1"; fail=1; }

echo "== $UUID =="

for f in metadata.json extension.js stylesheet.css; do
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
