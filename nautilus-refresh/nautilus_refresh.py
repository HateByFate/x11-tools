# nautilus_refresh.py — пункт «Обновить» в контекстном меню Nautilus (правый клик по фону).
#
# Зачем: в Проводнике Windows есть «Обновить», в Nautilus — только Ctrl+R.
# Расширение само клавиши не нажимает: nautilus-python 4.x не даёт доступа
# к внутреннему «перечитать каталог», поэтому запускается бинарник
# nautilus-refresh (тот же проект x11-tools), он и посылает Ctrl+R окну Nautilus.
#
# Установка: ~/.local/share/nautilus-python/extensions/nautilus_refresh.py
# Требует пакет python3-nautilus. После установки перезапустить Nautilus: nautilus -q
import os
import shutil
import subprocess
from typing import List

from gi.repository import GObject, Nautilus

BINARY_NAME = "nautilus-refresh"


def _binary_path() -> str:
    """PATH у процесса Nautilus не всегда содержит ~/.local/bin — проверяем оба места."""
    found = shutil.which(BINARY_NAME)
    if found:
        return found
    return os.path.join(os.path.expanduser("~"), ".local", "bin", BINARY_NAME)


class NautilusRefreshExtension(GObject.GObject, Nautilus.MenuProvider):
    def get_background_items(
        self,
        current_folder: Nautilus.FileInfo,
    ) -> List[Nautilus.MenuItem]:
        item = Nautilus.MenuItem(
            name="NautilusRefreshExtension::refresh",
            label="Обновить",
            tip="Перечитать содержимое папки (Ctrl+R)",
            icon="view-refresh",
        )
        item.connect("activate", self._on_activate, current_folder)
        return [item]

    def _on_activate(
        self,
        _item: Nautilus.MenuItem,
        _folder: Nautilus.FileInfo,
    ) -> None:
        try:
            subprocess.Popen(
                [_binary_path()],
                start_new_session=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError as err:
            print(f"nautilus-refresh: не удалось запустить {BINARY_NAME}: {err}")
