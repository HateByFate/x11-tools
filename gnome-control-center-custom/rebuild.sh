#!/bin/sh
# Сборка gnome-control-center с пунктом «Прослушивать микрофон» в панели «Звук».
# Сама логика loopback — утилита micmon из этого же проекта (micmon/micmon.c):
# панель только включает и выключает её.
#
#   ./rebuild.sh            собрать .deb в ~/.cache/gnome-control-center-custom
#   ./rebuild.sh install    собрать, поставить и зафиксировать пакеты
#
# WORKDIR=… задаёт другой каталог (исходник там переживает перезагрузку).
#
# Требования: deb-src и `sudo apt-get build-dep gnome-control-center`
# (около 50 пакетов, ставится один раз). Сборка — несколько минут.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORKDIR:-${XDG_CACHE_HOME:-$HOME/.cache}/gnome-control-center-custom}
# Версия в trixie меняется — каталог ищем, а не зашиваем.
SRC=$(find "$WORK" -maxdepth 1 -type d -name 'gnome-control-center-[0-9]*' 2>/dev/null | sort -V | tail -n1)

mkdir -p "$WORK"
cd "$WORK"

if [ -z "$SRC" ]; then
    apt-get source gnome-control-center
    SRC=$(find "$WORK" -maxdepth 1 -type d -name 'gnome-control-center-[0-9]*' | sort -V | tail -n1)
fi

if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then
    echo "ошибка: исходник gnome-control-center не найден в $WORK" >&2
    exit 1
fi

cd "$SRC"

# Версия: 1:48.4-1~deb13u1 → 1:48.4-1~deb13u1+our2. Cуффикс переписываем, а не
# добавляем: дерево может прийти из прошлой сборки с +our1.
OUR=+our20
ver=$(dpkg-parsechangelog -SVersion | sed 's/+our[0-9]*$//')
if ! head -n1 debian/changelog | grep -qF "($ver$OUR)"; then
    sed -i "1s/([^)]*)/($ver$OUR)/" debian/changelog
fi

# Строка «Прослушивать микрофон» в группе «Вход» (AdwSwitchRow) и её колбэк.
# Панель звука в 48.4 одна: отдельного cc-input-panel, как в GNOME 49, нет.
if ! grep -q 'mic_monitor_row' panels/sound/cc-sound-panel.ui; then
    patch -p1 --forward < "$HERE/01-mic-monitor.patch"
fi

# Переводы новых строк (только ru).
if ! grep -q '^msgid "Listen to _Microphone"$' po/ru.po; then
    patch -p1 --forward < "$HERE/02-po-ru.patch"
fi

# Одна шапка на всё окно (X-6 этап 2): шапка окна вынесена над
# AdwNavigationSplitView, у сайдбара своей шапки нет. Маркер — класс пилюли.
if ! grep -q 'cc-title-pill' shell/cc-window.ui; then
    patch -p1 --forward < "$HERE/03-single-topbar.patch"
fi

# Заголовки секций в сайдбаре (X-6 этап 3): порядок панелей по категориям
# GNOME и заголовки вместо GtkSeparator. Маркер — section_heading_new.
if ! grep -q 'section_heading_new' shell/cc-panel-list.c; then
    patch -p1 --forward < "$HERE/04-panel-sections.patch"
fi

if ! grep -q '^msgid "Connectivity"$' po/ru.po; then
    patch -p1 --forward < "$HERE/04-po-ru-sections.patch"
fi

# Поиск-пилюля в шапке окна (X-6 этап 4): GtkSearchBar переехал в AdwHeaderBar.
# Маркер — класс cc-search-bar.
if ! grep -q 'cc-search-bar' shell/cc-window.ui; then
    patch -p1 --forward < "$HERE/05-search-pill.patch"
fi

# «?» вместо «⋯» в шапке (X-7 этап 1): меню остаётся, меняется иконка
# и подсказка. help-browser-symbolic — кружок с вопросом (help-about — «i»).
if ! grep -q 'help-browser-symbolic' shell/cc-window.ui; then
    patch -p1 --forward < "$HERE/06-header-help.patch"
fi

# Главная «Обзор» (X-7 этап 2; X-9 этап 3 — по мокапу overview.png: hero,
# «Рабочая станция», «Ресурсы», «Состояние», «Полезные настройки»). Строка
# «Обзор» в сайдбаре, отказ от last-panel при старте. Маркер — id useful_box
# в новой разметке cc-overview.ui.
if [ ! -f shell/cc-overview.c ] || ! grep -q 'useful_box' shell/cc-overview.c; then
    if [ -f shell/cc-overview.c ]; then
        echo "ошибка: в дереве старый «Обзор» (до X-9 этапа 3); нужен свежий apt source" >&2
        exit 1
    fi
    patch -p1 --forward < "$HERE/07-overview.patch"
fi

if ! grep -q '^msgid "Useful settings"$' po/ru.po; then
    if grep -q '^msgid "Overview"$' po/ru.po; then
        echo "ошибка: в po/ru.po старые строки «Обзора»; нужен свежий apt source" >&2
        exit 1
    fi
    patch -p1 --forward < "$HERE/07-po-ru-overview.patch"
fi

# «Дисплей» как страница дизайн-системы (X-7 этап 3): заголовок, подзаголовок
# и пилюля состояния в контенте, шапка панели без своего заголовка.
# Маркер — id display_status_chip в шаблоне панели.
if ! grep -q 'display_status_chip' panels/display/cc-display-panel.ui; then
    patch -p1 --forward < "$HERE/08-display.patch"
fi

# Превью монитора в карточке «Монитор» (X-7 этап 3, шаг B): виджет в
# реальной пропорции режима, размер считает C. Маркер — id monitor_preview.
if ! grep -q 'monitor_preview' panels/display/cc-display-panel.ui; then
    patch -p1 --forward < "$HERE/09-display-preview.patch"
fi

# «Масштаб» отдельной карточкой (X-7 этап 3, шаг B, часть 2): строка
# масштаба вынесена из карточки монитора в свой boxed-list, сегменты
# показываются при 6 поддерживаемых масштабах. Маркер — id scale_listbox.
if ! grep -q 'scale_listbox' panels/display/cc-display-settings.ui; then
    patch -p1 --forward < "$HERE/10-display-scale.patch"
fi

# Ночной свет диалогом (X-7 этап 3, шаг B, часть 3): подстраница заменена
# AdwDialog, строка открывает её колбэком. Маркер — id night_light_dialog.
if ! grep -q 'night_light_dialog' panels/display/cc-display-panel.ui; then
    patch -p1 --forward < "$HERE/11-night-light-dialog.patch"
fi

# Жизненный цикл страницы «Обзора» (исправление X-7 этапа 2): страница из
# adw_navigation_page_new() плавающая (GIR: transfer none), при смене контента
# сплита она уничтожалась вместе с CcOverview, а указатели в окне становились
# висячими — CRITICAL cc_overview_get_header и SIGSEGV в show_overview при
# сворачивании окна. Окно держит свою ссылку и снимает её в dispose.
# Маркер — трасса при создании страницы.
if ! grep -q 'Overview page kept alive' shell/cc-window.c; then
    patch -p1 --forward < "$HERE/12-overview-lifecycle.patch"
fi

# Поиск по конкретным строкам настроек (X-7 этап 4): статический индекс
# «строка → панель» показывается в результатах поиска под категориями,
# клик открывает панель. Маркер — таблица search_index_items.
if ! grep -q 'search_index_items' shell/cc-panel-list.c; then
    patch -p1 --forward < "$HERE/13-search-index.patch"
fi

if ! grep -q '^msgid "Power Profile"$' po/ru.po; then
    patch -p1 --forward < "$HERE/13-po-ru-search-index.patch"
fi

# Питание как на десктопе (X-3): батарейные строки стоковый код и так прячет,
# поэтому убираем единственный ноутбучный пункт — «Автоматический режим
# ожидания». На машине без батарей группы автосна и подсказка не показываются.
# Маркер — трасса в cc_power_panel_constructed.
if ! grep -q 'auto-suspend groups hidden' panels/power/cc-power-panel.c; then
    patch -p1 --forward < "$HERE/14-power-desktop.patch"
fi

# Тема в Настройках (X-8): группа «Тема» в «Внешнем виде» — стекло вкл/выкл,
# прозрачность окон, терминала и панели. Значения пишет утилита theme-tset
# (theme/tset.py) и перегенерирует тему; панель только передаёт число.
# Маркер — путь к утилите в cc-background-panel.c.
if ! grep -q 'theme-tset' panels/background/cc-background-panel.c; then
    patch -p1 --forward < "$HERE/15-appearance-glass.patch"
fi

if ! grep -q '^msgid "Theme"$' po/ru.po; then
    patch -p1 --forward < "$HERE/15-po-ru-glass.patch"
fi

# Каркас окна и монолитный сайдбар (X-9 этап 2): окно 1120×720 (минимум
# 780×540) с классом cc-window, шапка 56 px без подложки, поиск и профиль
# закреплены в сайдбаре, навигация прокручивается отдельно, маски краёв
# показываются по состоянию прокрутки (sidebar_scroll). Маркер — id
# sidebar_fade_top в шаблоне окна.
if ! grep -q 'sidebar_fade_top' shell/cc-window.ui; then
    patch -p1 --forward < "$HERE/16-window-sidebar.patch"
fi

if ! grep -q '^msgid "Local Account"$' po/ru.po; then
    patch -p1 --forward < "$HERE/16-po-ru-sidebar.patch"
fi

# Патч, применившийся частично, оставляет *.rej; лучше упасть здесь.
rej=$(find . -name '*.rej' -print -quit)
if [ -n "$rej" ]; then
    echo "ошибка: патчи применились не полностью — есть $rej" >&2
    echo "дерево $SRC лучше удалить и собрать заново" >&2
    exit 1
fi

DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -uc -us -j"$(nproc)"

ver=$(dpkg-parsechangelog -SVersion)
# В имени файла .deb эпохи нет: 1:48.4-1~deb13u1+our1 → 48.4-1~deb13u1+our1.
vfile=${ver#*:}
printf 'gnome-control-center %s %s\n' "$ver" "$(date +%F)" > "$HERE/BUILT"

if [ "${1:-}" = "install" ]; then
    # Ставим ровно собранную версию по имени: в $WORK могут лежать .deb
    # прошлых сборок, и dpkg -i по маске поставил бы не тот.
    sudo dpkg -i \
        "$WORK/gnome-control-center_${vfile}_amd64.deb" \
        "$WORK/gnome-control-center-data_${vfile}_all.deb"
    # dpkg -i сбрасывает «hold» — возвращаем сразу, иначе apt upgrade
    # вернёт стоковые Настройки и пункт исчезнет.
    sudo apt-mark hold gnome-control-center gnome-control-center-data
fi
