#!/usr/bin/env python3
"""Ставит в иконочную тему Win11-Menus настоящие Fluent System Icons (MIT).

Имена нужны те, что запрашивает Nautilus (см. README): таблица в бинарнике
`strings -a /usr/bin/nautilus | grep -A30 folder-new-symbolic`.

Скачивает SVG 20px "regular" из microsoft/fluentui-system-icons и
перекрашивает их в currentColor, чтобы GTK подставлял цвет текста меню.
"""

import pathlib
import re
import urllib.parse
import urllib.request

HERE = pathlib.Path(__file__).resolve().parent
THEME = HERE / "theme"
ACTIONS = THEME / "scalable/actions"

BASE = "https://raw.githubusercontent.com/microsoft/fluentui-system-icons/main/assets"
SIZE = 20  # 20px-сетка, GTK масштабирует в 16

# наш файл -> варианты имени иконки Fluent (берётся первый, который скачался)
MAP = {
    "folder-new-symbolic": ["folder_add"],
    "document-new-symbolic": ["document_add"],
    "document-open-symbolic": ["open"],
    "folder-open-symbolic": ["folder_open"],
    "utilities-terminal-symbolic": ["window_console", "terminal"],
    "system-run-symbolic": ["play", "run"],
    "edit-paste-symbolic": ["clipboard_paste"],
    "emblem-symbolic-link": ["link"],
    "edit-select-all-symbolic": ["select_all_on", "select_all"],
    "document-properties-symbolic": ["settings", "options", "document_bulleted_list"],
    "package-x-generic-symbolic": ["archive", "box_multiple"],
    "tab-new-symbolic": ["tab_add", "tab"],
    "window-new": ["window_new"],
    "media-eject-symbolic": ["arrow_eject", "eject"],
    "media-removable-symbolic": ["usb_plug", "usb_stick"],
    "edit-cut-symbolic": ["cut"],
    "edit-copy-symbolic": ["copy"],
    "folder-move": ["folder_arrow_right", "folder_move"],
    "folder-copy": ["folder_copy"],
    "document-edit-symbolic": ["edit"],
    "image-x-generic-symbolic": ["image"],
    "edit-delete-symbolic": ["delete"],
    "edit-undo-symbolic": ["arrow_undo"],
    "list-remove-symbolic": ["list", "text_bullet_list"],
    # добавились из таблицы патча (в патче их 29)
    "drive-harddisk-symbolic": ["hard_drive", "drive"],
    "drive-removable-media-symbolic": ["hard_drive", "usb_plug"],
    "non-starred-symbolic": ["star"],
    "user-trash-symbolic": ["bin_empty", "delete"],
    "user-trash-full-symbolic": ["bin_full", "delete"],
}


def title(snake):
    return " ".join(p.capitalize() for p in snake.split("_"))


def fetch(snake):
    folder = urllib.parse.quote(title(snake))
    url = f"{BASE}/{folder}/SVG/ic_fluent_{snake}_{SIZE}_regular.svg"
    try:
        with urllib.request.urlopen(url, timeout=25) as r:
            return r.read().decode("utf-8")
    except Exception:
        return None


def to_current_color(svg):
    # Fluent кладёт жёсткий #212121 — меняем на currentColor, чтобы GTK красил
    svg = re.sub(r'fill="#[0-9a-fA-F]{3,6}"', 'fill="currentColor"', svg)
    svg = re.sub(r'stroke="#[0-9a-fA-F]{3,6}"', 'stroke="currentColor"', svg)
    # путь без fill внутри svg fill="none" останется невидимым
    svg = svg.replace('viewBox="0 0 20 20" fill="none"', 'viewBox="0 0 20 20" fill="currentColor"')
    return svg


if __name__ == "__main__":
    ACTIONS.mkdir(parents=True, exist_ok=True)
    done, failed = [], []
    for name, variants in MAP.items():
        for v in variants:
            raw = fetch(v)
            if raw:
                (ACTIONS / f"{name}.svg").write_text(to_current_color(raw), encoding="utf-8")
                done.append((name, v))
                break
        else:
            failed.append((name, variants))
    print(f"скачано: {len(done)}")
    for n, v in done:
        print(f"  {n:32} <- {v}")
    if failed:
        print("НЕ НАЙДЕНО:")
        for n, v in failed:
            print("  ", n, v)
