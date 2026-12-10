#!/usr/bin/env python3
"""Раскраска иконок темы Win11-Menus.

1) Имена с суффиксом -symbolic GTK перекрашивает сам: цвет задаётся классом
   .warning / .success, а конкретные цвета — CSS-палитрой -gtk-icon-palette
   (см. ~/.config/gtk-4.0/menu-icons.css).
2) Имена без суффикса GTK не перекрашивает — им цвет прописывается в SVG.

Скрипт идемпотентный: класс снимается и ставится заново, fill заменяется.
"""

import pathlib
import re

HERE = pathlib.Path(__file__).resolve().parent
A = HERE / "theme" / "scalable" / "actions"

AMBER = "#FFC799"   # папки — акцент темы Vesper
LIGHT = "#E9E9EE"   # текст темы

# символические -> класс палитры
CLASSED = {
    "folder-new-symbolic": "warning",
    "folder-open-symbolic": "warning",
    "utilities-terminal-symbolic": "success",
}

# не-символические -> жёсткий цвет
FIXED = {
    "folder-move": AMBER,
    "folder-copy": AMBER,
    "window-new": LIGHT,
    "emblem-symbolic-link": LIGHT,
}


def strip_class(t):
    return re.sub(r'<path class="[^"]*" ', "<path ", t)


def main():
    for name, cls in CLASSED.items():
        p = A / f"{name}.svg"
        t = strip_class(p.read_text())
        t = t.replace("<path d=", f'<path class="{cls}" d=')
        p.write_text(t, encoding="utf-8")
        print(f"{name:32} class={cls}")

    for name, color in FIXED.items():
        p = A / f"{name}.svg"
        t = p.read_text()
        t = re.sub(r'fill="(currentColor|#[0-9a-fA-F]{3,6})"', f'fill="{color}"', t)
        p.write_text(t, encoding="utf-8")
        print(f"{name:32} fill={color}")


if __name__ == "__main__":
    main()
