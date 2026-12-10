#!/bin/sh
# Пересборка nautilus со скрываемыми местами в сайдбаре.
#
#   ./rebuild.sh            собрать .deb в /tmp/opencode/nautilus-places-hide
#   ./rebuild.sh install    собрать и поставить (нужен sudo)
#
# Требования: deb-src в sources.list, пакеты из `apt-get build-dep nautilus`
# и gtk-doc-tools (debian/rules собирает с -Ddocs=true).
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORKDIR:-/tmp/opencode/nautilus-places-hide}
SRC=$WORK/nautilus-48.3

mkdir -p "$WORK"

if [ ! -d "$SRC" ]; then
    cd "$WORK"
    apt-get source nautilus
fi

cd "$SRC"

# Патч идемпотентен: накладываем только на чистый исходник.
if ! grep -q "place_is_hidden" src/gtk/nautilusgtkplacessidebar.c; then
    for p in "$HERE"/*.patch; do
        patch -p1 --forward < "$p"
    done
fi

DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -uc -us -j"$(nproc)"

if [ "${1:-}" = "install" ]; then
    sudo dpkg -i "$WORK"/nautilus_*_amd64.deb
    nautilus -q || true
fi
