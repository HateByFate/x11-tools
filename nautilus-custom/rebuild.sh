#!/bin/sh
# Объединённая сборка Nautilus со всеми нашими правками:
#   • скрываемые места в сайдбаре (nautilus-places-hide);
#   • иконки в контекстном меню (nautilus-menu-icons);
#   • без пунктов «Отправить по эл. почте…» и «Видимые столбцы…»;
#   • «Отправить в корзину» → «Удалить» прямо в переводе.
#
# Раньше это были отдельные сборки, и установка одной затирала другую
# (у всех один /usr/bin/nautilus и один nautilus.mo). Теперь пакет один.
#
#   ./rebuild.sh            собрать .deb в /tmp/opencode/nautilus-custom
#   ./rebuild.sh install    собрать и поставить
#
# Требования: deb-src, `apt-get build-dep nautilus`, gtk-doc-tools.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
PLACES=$ROOT/nautilus-places-hide
ICONS=$ROOT/nautilus-menu-icons
WORK=${WORKDIR:-/tmp/opencode/nautilus-custom}
SRC=$WORK/nautilus-48.3

mkdir -p "$WORK"
cd "$WORK"

if [ ! -d "$SRC" ]; then
    apt-get source nautilus
fi

cd "$SRC"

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

DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -uc -us -j"$(nproc)"

if [ "${1:-}" = "install" ]; then
    # переводы собираются в отдельный nautilus-data — без него .mo останется старым
    sudo dpkg -i "$WORK"/nautilus_*_amd64.deb "$WORK"/nautilus-data_*_all.deb
    nautilus -q || true
fi
