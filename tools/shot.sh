#!/bin/sh
# Снимок окна приложения для проверки вида (X-7 и правки Nautilus).
#
#   ./tools/shot.sh <часть заголовка окна> <файл.png>
#
# X11: окно ищется в дереве X-окон (xwininfo) и снимается import'ом.
# Wayland: окна Wayland-клиентов снять нельзя — ни DBus-скриншот Shell
# («Screenshot is not allowed»), ни портал (отдаёт весь экран). Поэтому
# проверяемое приложение запускается под XWayland:
#
#   GDK_BACKEND=x11 GSK_RENDERER=cairo gnome-control-center display &
#   ./tools/shot.sh Дисплей /tmp/opencode/gcc.png
#
# GSK_RENDERER=cairo не случаен: под XWayland на NVIDIA EGL не поднимается
# (libEGL warning: egl: failed to create dri2 screen), и окно исчезает.
#
# Скрипт только снимает окно; запуск и остановка — на вызывающем.
set -eu

if [ $# -lt 2 ]; then
    echo "использование: $0 <часть заголовка> <файл.png>" >&2
    exit 2
fi

title=$1
out=$2
i=0

while [ $i -lt 20 ]; do
    id=$(xwininfo -root -tree 2>/dev/null |
         grep '"' | grep -F -- "$title" | awk '{print $1}' | head -n1 || true)
    if [ -n "$id" ]; then
        import -window "$id" "$out" 2>/dev/null && {
            echo "$out: $id"
            exit 0
        }
    fi
    i=$((i + 1))
    sleep 0.5
done

echo "окно «$title» не найдено: приложение, вероятно, Wayland-клиент." >&2
echo "запустите его так: GDK_BACKEND=x11 GSK_RENDERER=cairo <команда>" >&2
exit 1
