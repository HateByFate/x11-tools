#!/bin/sh
# Локальная сборка mutter с правками gnome-tools:
#   • голая (без модификаторов) средняя кнопка над окном kitty начинает
#     перемещение окна — как в X11-утилите midmove, но на уровне compositor;
#   • отпускание средней кнопки это перемещение завершает (иначе при
#     resize-with-right-button=true окно оставалось на курсоре до клика).
#
# Почему патч, а не расширение Shell: на Wayland mutter отдаёт нажатие
# Wayland-клиенту сам (meta_wayland_seat_handle_event) и возвращает
# CLUTTER_EVENT_STOP ещё до доставки события актёрам сцены. Поэтому
# global.stage сигнала 'captured-event' над окном клиента не получает
# вообще, и расширение перехватить кнопку не может (проверено
# 2026-12-11: у расширения ноль событий, у виртуального указателя —
# есть, потому что логические устройства mutter клиенту не отдаёт).
#
#   ./rebuild.sh            собрать .deb в ~/.cache/mutter-custom
#   ./rebuild.sh install    собрать, поставить и зафиксировать пакеты
#
# WORKDIR=… задаёт другой каталог с исходником.
#
# Требования: deb-src, `sudo apt-get build-dep mutter`.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORKDIR:-${XDG_CACHE_HOME:-$HOME/.cache}/mutter-custom}
# Версия mutter в trixie меняется — каталог ищем, а не зашиваем.
SRC=$(find "$WORK" -maxdepth 1 -type d -name 'mutter-[0-9]*' 2>/dev/null | sort -V | tail -n1)

mkdir -p "$WORK"
cd "$WORK"

if [ -z "$SRC" ]; then
    apt-get source mutter
    SRC=$(find "$WORK" -maxdepth 1 -type d -name 'mutter-[0-9]*' | sort -V | tail -n1)
fi

if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then
    echo "ошибка: исходник mutter не найден в $WORK" >&2
    exit 1
fi

cd "$SRC"

# Версия 48.7-0+deb13u1 → 48.7-0+deb13u1+our2: видно в dpkg -l, и apt
# считает сборку новее дистрибутивной. Суффикс переписываем, а не
# добавляем — дерево может прийти из прошлой сборки с +ourN.
OUR=+our2
ver=$(dpkg-parsechangelog -SVersion | sed 's/+our[0-9]*$//')
if ! head -n1 debian/changelog | grep -qF "($ver$OUR)"; then
    sed -i "1s/([^)]*)/($ver$OUR)/" debian/changelog
fi

# Идемпотентность: у каждого патча свой маркер, потому что дерево может
# прийти из прошлой сборки, где первый патч уже лёг (например, +our1).
apply_patch() {
    if ! grep -qF "$2" "$1"; then
        patch -p1 --forward < "$HERE/$3"
    fi
}

# Перемещение окна kitty голой средней кнопкой (src/core/window.c).
apply_patch src/core/window.c \
    'g_strcmp0 (window->res_class, "kitty")' 01-kitty-middle-drag.patch
# Отпускание средней кнопки завершает перемещение (meta-window-drag.c):
# без этого при resize-with-right-button=true окно висело на курсоре
# до следующего клика.
apply_patch src/compositor/meta-window-drag.c \
    '[gnome-tools] middle: отпускание средней кнопки' \
    02-middle-release-ends-drag.patch

# Патч, применённый наполовину, ловим до сборки, а не в meson.
if find . -name '*.rej' | grep -q .; then
    echo "ошибка: остались *.rej — патч не лёг целиком" >&2
    exit 1
fi

# Тесты mutter в этой системе не проходят: два GL-теста
# (cogl-test-offscreen-texture-formats-gl3, color-state-transform) падают
# в Xvfb без GL. Нам они ничего не проверяют, поэтому пропускаем.
DEB_BUILD_OPTIONS="parallel=$(nproc) nocheck" dpkg-buildpackage -b -uc -us -j"$(nproc)"

# Что именно собрано — видно и через месяц.
printf 'mutter %s\nсобрано %s\n' "$ver$OUR" "$(date '+%Y-%m-%d %H:%M')" > "$HERE/BUILT"

if [ "${1:-}" = install ]; then
    # ВАЖНО: у gir1.2-mutter-16 и libmutter-16-0 в Depends стоит жёсткое
    # «= версия». Если поставить только libmutter, стоковый gir станет
    # неудовлетворимым, и `apt-get -f install` снесёт gnome-shell со всеми
    # зависимостями (так и случилось 2026-12-11). Ставим и держим четвёрку.
    sudo dpkg -i "$WORK"/libmutter-16-0_*deb \
                 "$WORK"/mutter-common_*deb \
                 "$WORK"/mutter-common-bin_*deb \
                 "$WORK"/gir1.2-mutter-16_*deb
    sudo apt-mark hold libmutter-16-0 mutter-common mutter-common-bin \
                        gir1.2-mutter-16
    echo
    echo "поставлено $ver$OUR: libmutter-16-0, mutter-common, mutter-common-bin, gir1.2-mutter-16 (все на hold)"
    echo "изменения вступят в силу после перезагрузки (compositor в памяти)"
fi
