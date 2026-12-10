#!/bin/sh
# Проверка, что в системе стоит именно наша сборка Nautilus.
# Код возврата 0 — всё на месте, 1 — что-то не так (видно по строкам FAIL).
#
#   ./nautilus-custom/check.sh
#   make check-nautilus
set -u

BIN=${NAUTILUS_BIN:-/usr/bin/nautilus}
MO=${NAUTILUS_MO:-/usr/share/locale/ru/LC_MESSAGES/nautilus.mo}
BUILT=$(dirname "$0")/BUILT
fail=0

ok()  { printf 'ok:   %s\n' "$1"; }
bad() { printf 'FAIL: %s\n' "$1"; fail=1; }

if [ -x "$BIN" ]; then
    ok "бинарник на месте: $BIN"
else
    bad "нет $BIN"
    exit 1
fi

# 1. nautilus-places-hide: акции скрытия мест в сайдбаре.
if [ "$(strings "$BIN" | grep -cE 'show-place-|Show in Sidebar')" -gt 0 ]; then
    ok "сайдбар: «Скрыть» / «Показывать в сайдбаре»"
else
    bad "сайдбар: нет show-place- — стоит стоковый Nautilus"
fi

# 2. nautilus-menu-icons: вставка иконок в пункты меню.
if strings "$BIN" | grep -q 'nautilus_menu_icons_install'; then
    ok "меню: иконки в контекстном меню"
else
    bad "меню: нет nautilus_menu_icons_install"
fi

# 3. Пункт «Отправить по эл. почте…» убран из разметки.
if [ "$(strings "$BIN" | grep -c 'view.send-email')" -eq 0 ]; then
    ok "меню: «Отправить по эл. почте…» убран"
else
    bad "меню: пункт «Отправить по эл. почте…» на месте"
fi

# 4. Перевод: «Отправить в корзину» → «Удалить».
if command -v msgunfmt >/dev/null 2>&1; then
    if msgunfmt "$MO" 2>/dev/null | grep -A1 '^msgid "Mo_ve to Trash"$' | grep -q '^msgstr "_Удалить"$'; then
        ok "перевод: «Mo_ve to Trash» → «Удалить»"
    else
        bad "перевод: в $MO старое «Отправить в корзину»"
    fi
else
    bad "нет msgunfmt (пакет gettext) — перевод не проверить"
fi

# 5. Единая шапка: кнопка «⋯» перенесена в NautilusToolbar (патч 02/03).
if strings "$BIN" | grep -q 'app_menu_button'; then
    ok "шапка: одна общая, меню «⋯» в ней"
else
    bad "шапка: нет app_menu_button — стоит сборка без единой шапки"
fi

# 6. Версия установленного пакета совпадает с записью о последней сборке.
if [ -f "$BUILT" ]; then
    want=$(awk '{print $2}' "$BUILT")
    have=$(dpkg-query -W -f='${Version}' nautilus 2>/dev/null || true)
    if [ "$want" = "$have" ]; then
        ok "версия: $have (как в BUILT)"
    else
        bad "версия: стоит $have, собрано было $want"
    fi
else
    printf 'note: %s нет — сведения о сборке неизвестны\n' "$BUILT"
fi

[ "$fail" = 0 ] && printf '\nнаша сборка на месте.\n' || printf '\nстоит НЕ наша сборка или она неполная.\n' >&2
exit "$fail"
