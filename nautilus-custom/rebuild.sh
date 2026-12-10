#!/bin/sh
# Объединённая сборка Nautilus со всеми нашими правками:
#   • скрываемые места в сайдбаре (nautilus-places-hide);
#   • иконки в контекстном меню (nautilus-menu-icons);
#   • без пунктов «Отправить по эл. почте…» и «Видимые столбцы…»;
#   • «Отправить в корзину» → «Удалить» прямо в переводе;
#   • шапка как в референсе: история и путь слева, поиск справа
#     (nautilus-toolbar-layout).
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

# Версия пакета: 48.3-2 → 48.3-2+our1. Нужна, чтобы свою сборку было видно
# в dpkg -l (иначе она не отличима от дистрибутивной) и чтобы apt считал её
# новее оригинала — плюс-версия больше по правилам сравнения Debian.
if ! head -n1 debian/changelog | grep -q '+our'; then
    ver=$(dpkg-parsechangelog -SVersion)
    sed -i "1s/($ver)/($ver+our1)/" debian/changelog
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
