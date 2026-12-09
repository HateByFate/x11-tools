# nautilus_refresh.py — пункт «Обновить» в контекстном меню Nautilus (правый клик по фону).
#
# Зачем: в Проводнике Windows есть «Обновить», в Nautilus — только Ctrl+R.
#
# Как работает: у Nautilus есть действие GActions «slot.reload» на виджете
# NautilusWindowSlot — это ровно то, что делает Ctrl+R (см. nautilus-list-view.c:
# gtk_widget_activate_action (GTK_WIDGET (self), "slot.reload", NULL)).
# Расширение вызывает его прямо в процессе: мгновенно, без внешнего процесса,
# без перехвата фокуса и без XTest. Работает и на X11, и на Wayland.
#
# Если действие не найдено (другая версия Nautilus), используется старый путь:
# бинарник nautilus-refresh нажимает Ctrl+R через XTest (только X11).
#
# Установка: ~/.local/share/nautilus-python/extensions/nautilus_refresh.py
# Требует пакет python3-nautilus. После установки перезапустить Nautilus: nautilus -q
import os
import shutil
import subprocess
from typing import List

import gi

try:
    gi.require_version("Gtk", "4.0")
except ValueError:  # уже загружено с другой версией — не наша забота
    pass

from gi.repository import GObject, Gtk, Nautilus  # noqa: E402

BINARY_NAME = "nautilus-refresh"
RELOAD_ACTION = "slot.reload"
MAX_WIDGETS = 4000


def _binary_path() -> str:
    """PATH у процесса Nautilus не всегда содержит ~/.local/bin — проверяем оба места."""
    found = shutil.which(BINARY_NAME)
    if found:
        return found
    return os.path.join(os.path.expanduser("~"), ".local", "bin", BINARY_NAME)


def _walk(window: Gtk.Widget):
    """Обход дерева виджетов окна в ширину (GTK4: без единого списка детей)."""
    stack = [window]
    seen = 0
    while stack and seen < MAX_WIDGETS:
        widget = stack.pop()
        seen += 1
        yield widget
        child = widget.get_first_child()
        while child is not None:
            stack.append(child)
            child = child.get_next_sibling()


def _candidate_windows():
    """Сначала активное окно, затем все окна приложения (на случай, если активного нет)."""
    app = Gtk.Application.get_default()
    active = app.get_active_window() if app is not None else None
    if active is not None:
        yield active

    toplevels = Gtk.Window.get_toplevels()
    for index in range(toplevels.get_n_items()):
        window = toplevels.get_item(index)
        if window is not active:
            yield window


def reload_active_window() -> bool:
    """Перечитать каталог текущей вкладки активного окна Nautilus.

    Действие «slot.reload» объявлено на слоте — потомке окна, а activate_action()
    ищет действие у виджета и его предков, поэтому идём по дереву вниз
    и вызываем на каждом: сработает на первом же, где действие найдено.
    """
    for window in _candidate_windows():
        if not isinstance(window, Gtk.Widget):
            continue
        for widget in _walk(window):
            try:
                if widget.activate_action(RELOAD_ACTION, None):
                    return True
            except (AttributeError, TypeError):
                continue
    return False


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
        if reload_active_window():
            return

        # Запасной путь: старые/незнакомые версии Nautilus, где действия нет.
        try:
            subprocess.Popen(
                [_binary_path()],
                start_new_session=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError as err:
            print(f"nautilus-refresh: не удалось обновить папку: {err}")
