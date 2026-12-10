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

# 5. Единая шапка: кнопка меню/настроек перенесена в NautilusToolbar (патч 02).
if strings "$BIN" | grep -q 'app_menu_button'; then
    ok "шапка: одна общая, кнопка настроек в ней"
else
    bad "шапка: нет app_menu_button — стоит сборка без единой шапки"
fi

# 6. Окно настроек вместо поповера (nautilus-settings-window).
# Маркер — строка из C, а не из .ui: .ui лежит в gresource сжатым.
if strings "$BIN" | grep -q 'settings-action'; then
    ok "настройки: окно с сайдбаром"
else
    bad "настройки: нет settings-action — поповер «⋯» на месте"
fi

# 7. Шестерёнка открывает окно: класс settings-button в шаблоне шапки.
if strings "$BIN" | grep -q 'preferences-system-symbolic'; then
    ok "настройки: шестерёнка с действием app.preferences"
else
    bad "настройки: кнопка шапки не переделана"
fi

# 8. Перевод новых строк окна настроек.
if command -v msgunfmt >/dev/null 2>&1; then
    if msgunfmt "$MO" 2>/dev/null | grep -A1 '^msgid "Behavior"$' | grep -q '^msgstr "Поведение"$'; then
        ok "перевод: окно настроек (Behavior → Поведение)"
    else
        bad "перевод: в $MO нет строк окна настроек"
    fi
else
    bad "нет msgunfmt — переводы окна настроек не проверить"
fi

# 10. Столбцы списка в окне настроек (nautilus-list-columns).
if strings "$BIN" | grep -q 'column_star_row'; then
    ok "настройки: «Столбцы списка»"
else
    bad "настройки: нет группы «Столбцы списка»"
fi

# 11. Ключ «звезды» в схеме настроек.
if gsettings list-keys org.gnome.nautilus.list-view 2>/dev/null | grep -qx 'show-star-column'; then
    ok "настройки: ключ show-star-column"
else
    bad "настройки: в схеме нет show-star-column"
fi

# 12. Переключение вкладок: CSS-анимация в style.css приложения
# (nautilus-toolbar-layout/08). style.css не сжат, поэтому виден в strings.
if strings "$BIN" | grep -q 'nautilus-tab-switch-a'; then
    ok "вкладки: анимация переключения"
else
    bad "вкладки: нет nautilus-tab-switch-a — патч 08 не попал в сборку"
fi

# 13. Версия установленного пакета совпадает с записью о последней сборке.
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
