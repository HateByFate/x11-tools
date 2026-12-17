#!/bin/sh
# Проверка, что в системе стоят Настройки GNOME с пунктом «Прослушивать
# микрофон» и что micmon на месте. Код 1 при любом провале.
set -u

fail=0
ok()   { printf '  ok   %s\n' "$1"; }
bad()  { printf '  FAIL %s\n' "$1"; fail=1; }

echo "== gnome-control-center / micmon =="

MICMON=$(command -v micmon 2>/dev/null || true)
if [ -z "$MICMON" ] && [ -x "$HOME/.local/bin/micmon" ]; then
    MICMON="$HOME/.local/bin/micmon"
fi

ver=$(dpkg-query -W -f='${Version}' gnome-control-center 2>/dev/null || true)
case "$ver" in
    *+our*) ok "версия пакета $ver" ;;
    "")     bad "gnome-control-center не установлен" ;;
    *)      bad "версия $ver — не наша сборка (нет +our)" ;;
esac

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'mic_monitor_row'; then
    ok "строка mic_monitor_row есть в шаблоне панели"
else
    bad "mic_monitor_row не найдена в /usr/bin/gnome-control-center"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'cc-title-pill'; then
    ok "одна шапка окна: пилюля cc-title-pill в шаблоне (X-6 этап 2)"
else
    bad "cc-title-pill не найдена — шапка окна стоковая"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'section-heading'; then
    ok "заголовки секций сайдбара (X-6 этап 3)"
else
    bad "section-heading не найдена — в сайдбаре разделители"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'cc-search-bar'; then
    ok "поиск-пилюля в шапке окна (X-6 этап 4)"
else
    bad "cc-search-bar не найдена — поиск отдельной полосой"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'help-browser-symbolic'; then
    ok "«?» вместо «⋯» в шапке (X-7 этап 1)"
else
    bad "help-browser-symbolic не найдена — в шапке «⋯»"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'cc-overview.ui'; then
    ok "главная «Обзор» в шаблоне (X-7 этап 2)"
else
    bad "cc-overview.ui не найдена — главной страницы нет"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'cc-overview-hero'; then
    ok "«Обзор»: hero-баннер и карточки по мокапу (X-9 этап 3)"
else
    bad "cc-overview-hero не найдена — «Обзор» не по мокапу overview.png"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'useful_box'; then
    ok "«Обзор»: «Полезные настройки» — 5 плиток (X-9 этап 3)"
else
    bad "useful_box не найдена — нет плиток «Полезные настройки»"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'Overview page kept alive'; then
    ok "«Обзор»: страница держится ссылкой окна (фикс CRITICAL)"
else
    bad "«Обзор»: страница не удерживается — CRITICAL при сворачивании"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'display_status_chip'; then
    ok "«Дисплей»: заголовок страницы и пилюля состояния (X-7 этап 3)"
else
    bad "display_status_chip не найдена — панель «Дисплей» без заголовка страницы"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'monitor_preview'; then
    ok "«Дисплей»: превью монитора в карточке (X-7 этап 3, шаг B)"
else
    bad "monitor_preview не найдена — карточка «Монитор» без превью"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'scale_listbox'; then
    ok "«Дисплей»: «Масштаб» отдельной карточкой (X-7 этап 3, шаг B)"
else
    bad "scale_listbox не найдена — масштаб строкой в карточке монитора"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'night_light_dialog'; then
    ok "«Дисплей»: ночной свет диалогом, а не подстраницей (X-7 этап 3, шаг B)"
else
    bad "night_light_dialog не найдена — ночной свет подстраницей"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'loopback, mic monitoring, listen'; then
    ok "поиск: индекс конкретных строк настроек (X-7 этап 4)"
else
    bad "индекса поиска нет — ищутся только категории"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'theme-tset'; then
    ok "«Внешний вид»: группа «Тема» со стеклом и прозрачностью (X-8)"
else
    bad "theme-tset не найдена — группы «Тема» в «Внешнем виде» нет"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'auto-suspend groups hidden'; then
    ok "«Питание»: на десктопе нет автосна (X-3)"
else
    bad "auto-suspend groups hidden не найдена — автосон показывается на десктопе"
fi

if msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo 2>/dev/null \
        | grep -q 'Профиль питания'; then
    ok "перевод строк индекса поиска («Профиль питания» и др.)"
else
    bad "в ru .mo нет перевода строк индекса поиска"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'cc-sidebar-nav'; then
    ok "каркас окна и монолитный сайдбар (X-9 этап 2)"
else
    bad "cc-sidebar-nav не найдена — сайдбар стоковый"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'sidebar_fade_top'; then
    ok "сайдбар: маски краёв по прокрутке (X-9 этап 2)"
else
    bad "sidebar_fade_top не найдена — маски сайдбара статичные"
fi

if strings /usr/bin/gnome-control-center 2>/dev/null | grep -q 'cc-profile-account'; then
    ok "сайдбар: поиск и профиль в отдельных зонах (X-9 этап 2)"
else
    bad "cc-profile-account не найдена — профиля в сайдбаре нет"
fi

if msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo 2>/dev/null \
        | grep -q 'Подключения'; then
    ok "перевод заголовков секций («Подключения» и др.)"
else
    bad "в ru .mo нет заголовков секций"
fi

if msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo 2>/dev/null \
        | grep -q 'Локальная учётная запись'; then
    ok "перевод профиля сайдбара (X-9 этап 2)"
else
    bad "в ru .mo нет подписи профиля сайдбара"
fi

if msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo 2>/dev/null \
        | grep -q 'Полезные настройки'; then
    ok "перевод нового «Обзора» («Полезные настройки» и др., X-9 этап 3)"
else
    bad "в ru .mo нет перевода новых строк «Обзора» (X-9 этап 3)"
fi

if msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo 2>/dev/null \
        | grep -q 'Неизвестно'; then
    ok "перевод статуса обновлений («Неизвестно», X-9 этап 3)"
else
    bad "в ru .mo нет перевода «Неизвестно»"
fi

if msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo 2>/dev/null \
        | grep -q 'Прослушивать микрофон'; then
    ok "русский перевод новой строки на месте"
else
    bad "в ru .mo нет «Прослушивать микрофон»"
fi

if apt-mark showhold 2>/dev/null | grep -qx 'gnome-control-center'; then
    ok "пакет на hold"
else
    bad "gnome-control-center не на hold — apt upgrade вернёт стоковый"
fi

if [ -n "$MICMON" ]; then
    ok "micmon установлен: $MICMON"
    # 1 — «выключено», это нормальное состояние.
    if "$MICMON" status >/dev/null 2>&1; then
        ok "micmon status: loopback включён"
    else
        ok "micmon status: loopback выключен"
    fi
else
    bad "micmon не найден (~/.local/bin/micmon) — строка в панели будет скрыта"
fi

echo
if [ "$fail" = 0 ]; then
    echo "всё на месте"
else
    echo "есть проблемы — см. FAIL выше"
fi
exit "$fail"
