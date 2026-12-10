#!/bin/sh
# Внимание: отдельная сборка сносила правки из соседних каталогов — у всех
# один /usr/bin/nautilus и один nautilus.mo. Поэтому эта цель теперь собирает
# объединённый пакет (места + иконки + перевод), см. ../nautilus-custom/.
echo "→ объединённая сборка nautilus-custom (места + иконки + перевод)"
exec "$(cd "$(dirname "$0")/../nautilus-custom" && pwd)/rebuild.sh" "$@"
