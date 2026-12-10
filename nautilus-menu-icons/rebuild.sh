#!/bin/sh
# Пересборка nautilus с иконками в контекстном меню.
#
#   ./rebuild.sh            собрать .deb в /tmp/opencode/nautilus-icons
#   ./rebuild.sh install    собрать и поставить
#
# Требования: deb-src, пакеты из `apt-get build-dep nautilus` + gtk-doc-tools.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORKDIR:-/tmp/opencode/nautilus-icons}
SRC=$WORK/nautilus-48.3

mkdir -p "$WORK"
cd "$WORK"

if [ ! -d "$SRC" ]; then
    apt-get source nautilus
fi

# Чистый исходник + наш код (патчи идемпотентны для свежей распаковки).
cd "$SRC"
if [ ! -f src/nautilus-menu-icons.c ]; then
    cp "$HERE/nautilus-menu-icons.c" "$HERE/nautilus-menu-icons.h" src/
    for p in "$HERE"/*.patch; do
        patch -p1 --forward < "$p"
    done
fi

DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -uc -us -j"$(nproc)"

if [ "${1:-}" = "install" ]; then
    sudo dpkg -i "$WORK"/nautilus_*_amd64.deb
    nautilus -q || true
fi
