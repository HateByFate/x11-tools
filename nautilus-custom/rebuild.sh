#!/bin/sh
# Объединённая сборка Nautilus со всеми нашими правками:
#   • скрываемые места в сайдбаре (nautilus-places-hide);
#   • иконки в контекстном меню (nautilus-menu-icons);
#   • без пунктов «Отправить по эл. почте…» и «Видимые столбцы…»;
#   • «Отправить в корзину» → «Удалить» прямо в переводе;
#   • шапка как в референсе: история и путь слева, поиск справа
#     (nautilus-toolbar-layout);
#   • одна общая шапка на всё окно, меню «⋯» в ней, сайдбар — плавающая
#     карточка (nautilus-toolbar-layout, патчи 02 и 03);
#   • «⋯» → шестерёнка, у кнопки режима убран «▾» с меню «Параметры
#     отображения» (nautilus-toolbar-layout, патч 04);
#   • поиск — лупа, которая разворачивается в пилюлю справа, путь по
#     ширине содержимого; клик мимо поля закрывает поиск (патчи 05, 09 и 10);
#   • значок поиска — обычная лупа, а не «папка с лупой» (патч 06);
#   • шестерёнка открывает полноценное окно настроек с сайдбаром вместо
#     поповера «⋯»; в окно переехали сочетания клавиш, действия окна,
#     справка и «О файлах» (nautilus-toolbar-layout/07 + nautilus-settings-window);
#   • в окне настроек — «Столбцы списка»: видимость столбцов списка и
#     отдельный выключатель «звезды» (nautilus-list-columns).
#
# Раньше это были отдельные сборки, и установка одной затирала другую
# (у всех один /usr/bin/nautilus и один nautilus.mo). Теперь пакет один.
#
#   ./rebuild.sh            собрать .deb в ~/.cache/nautilus-custom
#   ./rebuild.sh install    собрать и поставить
#
# WORKDIR=… задаёт другой каталог (исходник там переживает перезагрузку).
#
# Требования: deb-src, `apt-get build-dep nautilus`, gtk-doc-tools.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
PLACES=$ROOT/nautilus-places-hide
ICONS=$ROOT/nautilus-menu-icons
TOOLBAR=$ROOT/nautilus-toolbar-layout
SETTINGS=$ROOT/nautilus-settings-window
COLUMNS=$ROOT/nautilus-list-columns
WORK=${WORKDIR:-${XDG_CACHE_HOME:-$HOME/.cache}/nautilus-custom}
# Версия Nautilus в trixie меняется — каталог ищем, а не зашиваем.
SRC=$(find "$WORK" -maxdepth 1 -type d -name 'nautilus-[0-9]*' 2>/dev/null | sort -V | tail -n1)

mkdir -p "$WORK"
cd "$WORK"

if [ -z "$SRC" ]; then
    apt-get source nautilus
    SRC=$(find "$WORK" -maxdepth 1 -type d -name 'nautilus-[0-9]*' | sort -V | tail -n1)
fi

if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then
    echo "ошибка: исходник nautilus не найден в $WORK" >&2
    exit 1
fi

cd "$SRC"

# Версия пакета: 48.3-2 → 48.3-2+our4. Нужна, чтобы свою сборку было видно
# в dpkg -l (иначе она не отличима от дистрибутивной) и чтобы apt считал её
# новее оригинала — плюс-версия больше по правилам сравнения Debian.
# Суффикс переписываем, а не добавляем: дерево может прийти из прошлой
# сборки с +our1, иначе получилось бы +our1+our2.
OUR=+our12
ver=$(dpkg-parsechangelog -SVersion | sed 's/+our[0-9]*$//')
if ! head -n1 debian/changelog | grep -qF "($ver$OUR)"; then
    sed -i "1s/([^)]*)/($ver$OUR)/" debian/changelog
fi

have_places=0
grep -q "place_is_hidden" src/gtk/nautilusgtkplacessidebar.c && have_places=1
have_icons=0
[ -f src/nautilus-menu-icons.c ] && have_icons=1
have_labels=0
if grep -A1 '^msgid "Mo_ve to Trash"$' po/ru.po | grep -q '^msgstr "_Удалить"$'; then
    have_labels=1
fi

if [ "$have_places" = 0 ] && [ "$have_icons" = 0 ]; then
    patch -p1 --forward < "$PLACES/01-places-hide.patch"
    cp "$ICONS/nautilus-menu-icons.c" "$ICONS/nautilus-menu-icons.h" src/
    for p in "$ICONS"/*.patch; do
        patch -p1 --forward < "$p"
    done
elif [ "$have_places" = 0 ] || [ "$have_icons" = 0 ]; then
    echo "ошибка: $SRC пропатчен наполовину." >&2
    echo "Задай другой WORKDIR=… или удали каталог и запусти заново." >&2
    exit 1
fi

if [ "$have_labels" = 0 ]; then
    patch -p1 --forward < "$HERE/05-po-ru-labels.patch"
fi

# Шапка: история и путь слева, поиск справа. В стоке путь объявлен как
# child type="title" (GtkCenterBox центрирует его) — патч переносит его
# в группу start. После патча этой строки в файле нет, поэтому проверка
# по ней же и делает шаг идемпотентным.
if grep -q 'child type="title"' src/resources/ui/nautilus-toolbar.ui; then
    patch -p1 --forward < "$TOOLBAR/01-toolbar-left.patch"
fi

# Одна шапка на всё окно: NautilusToolbar поднят над AdwOverlaySplitView,
# у сайдбара убрана своя AdwHeaderBar, меню «⋯» перенесено в общую шапку.
if grep -q 'Search Everywhere' src/resources/ui/nautilus-window.ui; then
    patch -p1 --forward < "$TOOLBAR/02-single-topbar.patch"
fi

# Кнопке «⋯» в NautilusToolbar передаём модель app_menu из шаблона окна,
# чтобы подписи Undo/Redo продолжали обновляться.
if ! grep -q 'nautilus_toolbar_set_app_menu' src/nautilus-toolbar.c; then
    patch -p1 --forward < "$TOOLBAR/03-app-menu.patch"
fi

# Шапка: «⋯» → шестерёнка, у кнопки режима убран «▾» вместе с меню
# «Параметры отображения» (размер значков, сортировка, скрытые файлы).
# Маркер — класс view-toggle в шаблоне NautilusViewControls.
if ! grep -q 'class name="view-toggle"' src/resources/ui/nautilus-view-controls.ui; then
    patch -p1 --forward < "$TOOLBAR/04-header-tweaks.patch"
fi

# Поиск: справа круглая лупа, при нажатии она разворачивается в пилюлю
# с полем ввода, путь на это время убирается; клик мимо поля закрывает
# поиск. Путь — по ширине содержимого, но не шире 520 px.
if ! grep -q 'search_area_stack' src/resources/ui/nautilus-toolbar.ui; then
    patch -p1 --forward < "$TOOLBAR/05-search-pill.patch"
fi

# Значок поиска — обычная лупа (system-search-symbolic), как в Проводнике,
# а не «папка с лупой»: и на кнопке, и в префиксе открытого поля поиска.
if ! grep -q 'system-search-symbolic' src/resources/ui/nautilus-toolbar.ui; then
    patch -p1 --forward < "$TOOLBAR/06-search-icon.patch"
fi

# Шестерёнка больше не показывает поповер «⋯»: это обычная кнопка с
# действием app.preferences, она открывает окно настроек. Функция
# nautilus_toolbar_set_app_menu остаётся пустой, чтобы не менять окно.
if ! grep -q 'class name="settings-button"' src/resources/ui/nautilus-toolbar.ui; then
    patch -p1 --forward < "$TOOLBAR/07-settings-button.patch"
fi

# Переключение вкладок: новая страница въезжает справа (fade 0.55→1 +
# сдвиг 14 px за 170 мс). Класс ставит nautilus-window.c, сама анимация —
# в style.css приложения (его грузит GTK по resource base path).
if ! grep -q 'nautilus-tab-switch-a' src/resources/style.css; then
    patch -p1 --forward < "$TOOLBAR/08-tab-switch-animation.patch"
fi

# Клик по пустому месту шапки закрывает поиск: фон (windowhandle) фокус не
# забирает, поэтому focus-leave молчит и поиск оставался открытым.
if ! grep -q 'search_blank_press' src/nautilus-toolbar.c; then
    patch -p1 --forward < "$TOOLBAR/09-search-blank-click.patch"
fi

# То же для пустого места сайдбара: строки фокус забирают, а фон карточки —
# нет, поэтому поиск оставался открытым и там.
if ! grep -q 'on_sidebar_click_released' src/nautilus-window.c; then
    patch -p1 --forward < "$TOOLBAR/10-sidebar-blank-click.patch"
fi

# Окно настроек вместо AdwPreferencesDialog: AdwApplicationWindow →
# AdwToolbarView → AdwOverlaySplitView, сайдбар-карточка, компактный
# размер. В окно переехали сочетания клавиш, действия, справка и
# «О файлах». id строк прежние, привязки к gsettings не менялись.
if ! grep -q 'settings-card' src/resources/ui/nautilus-preferences-dialog.ui; then
    patch -p1 --forward < "$SETTINGS/01-preferences-window.patch"
fi

# Переводы новых строк окна (Поведение, Действия, Сочетания клавиш, …).
if ! grep -q '^msgid "Behavior"$' po/ru.po; then
    patch -p1 --forward < "$SETTINGS/02-po-ru-settings.patch"
fi

# Переход между разделами окна настроек: crossfade 180 мс вместо мгновенной
# подмены страницы (01 создаёт стек с transition-type=none).
if grep -q '<property name="transition-type">none</property>' \
        src/resources/ui/nautilus-preferences-dialog.ui; then
    patch -p1 --forward < "$SETTINGS/03-stack-transition.patch"
fi

# Прокрутка раздела — только по его содержимому: GtkStack по умолчанию
# вертикально однороден и получает высоту самого высокого раздела, из-за
# чего на коротких разделах скроллер прокручивался в пустоту.
if ! grep -q 'vhomogeneous' src/resources/ui/nautilus-preferences-dialog.ui; then
    patch -p1 --forward < "$SETTINGS/04-stack-non-homogeneous.patch"
fi

# Жизненный цикл окна настроек: закрытие прячет окно (hide-on-close), а не
# уничтожает — иначе gtk_window_present() по кэшу показывает пустой белый
# прямоугольник, который не реагирует ни на мышь, ни на закрытие. Плюс
# страховка от уничтоженного окна в кэше (gtk_window_get_child() == NULL).
if ! grep -q 'hide-on-close' src/resources/ui/nautilus-preferences-dialog.ui; then
    patch -p1 --forward < "$SETTINGS/05-preferences-lifecycle.patch"
fi

# Видимые столбцы списка в окне настроек («Видимые столбцы…» из меню мы
# убрали). Порядок — default-column-order, видимость — default-visible-columns;
# «звезда» — отдельный ключ org.gnome.nautilus.list-view show-star-column.
if ! grep -q 'column_star_row' src/resources/ui/nautilus-preferences-dialog.ui; then
    patch -p1 --forward < "$COLUMNS/01-list-columns.patch"
fi

# Переводы новой группы окна настроек («Столбцы списка», «Показывается всегда»).
if ! grep -q '^msgid "List View Columns"$' po/ru.po; then
    patch -p1 --forward < "$COLUMNS/02-po-ru-columns.patch"
fi

# Патч, применившийся частично, оставляет *.rej и «полусобранный» Nautilus.
# Лучше упасть здесь, чем поставить такое.
rej=$(find . -name '*.rej' -print -quit)
if [ -n "$rej" ]; then
    echo "ошибка: патчи применились не полностью — есть $rej" >&2
    echo "рядом лежит испорченный файл; дерево $SRC лучше удалить и собрать заново" >&2
    exit 1
fi

DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -uc -us -j"$(nproc)"

# Запись о сборке: какая версия и когда. Коммитится вместе с правками —
# по ней видно, что именно стоит в системе.
ver=$(dpkg-parsechangelog -SVersion)
printf 'nautilus %s %s\n' "$ver" "$(date +%F)" > "$HERE/BUILT"

if [ "${1:-}" = "install" ]; then
    # Ставим ровно собранную версию по имени: в $WORK могут лежать .deb
    # прошлых сборок, и dpkg -i по маске поставил бы не тот.
    # libnautilus-extension4 обязателен: nautilus зависит от него точной
    # версией (= ${binary:Version}), одной пары nautilus+nautilus-data мало.
    sudo dpkg -i \
        "$WORK/nautilus_${ver}_amd64.deb" \
        "$WORK/nautilus-data_${ver}_all.deb" \
        "$WORK/libnautilus-extension4_${ver}_amd64.deb"
    # dpkg -i сбрасывает «hold» у устанавливаемых пакетов — возвращаем сразу,
    # иначе следующий apt upgrade тихо поставит стоковый Nautilus.
    sudo apt-mark hold nautilus nautilus-data libnautilus-extension4
    nautilus -q || true
fi
