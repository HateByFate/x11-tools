#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Единый источник цветов темы -> конфиги kitty, GTK, Qt и Firefox.

Читает theme/tokens.toml и приводит к нему:
  ~/.config/kitty/theme.conf          (+ include в kitty.conf)
  ~/.config/gtk-4.0/gtk.css           (@define-color + старая сине-серая рампа)
  ~/.config/gtk-4.0/fluent-dark.css   (перекраска рампы)
  ~/.config/gtk-3.0/gtk.css           (перекраска рампы)
  ~/.config/qt5ct/colors/Vesper.conf  (+ color_scheme_path в qt5ct.conf)
  ~/.config/qt6ct/colors/Vesper.conf  (+ qt6ct.conf, если его нет)
  ~/.mozilla/firefox/<профиль>/chrome/vesper-palette.css (+ @import)

GNOME Shell-тему (kitty-glass-shell) не правит: она уже в палитре #101010,
генератор только проверяет, что панель и акцент не разъехались с токенами.

Запуск:
  python3 theme/gen.py            # сухой прогон: что и на сколько изменится
  python3 theme/gen.py --apply    # записать (с бэкапами)
  python3 theme/gen.py --check    # код 1, если файлы разошлись с токенами
"""

import argparse
import difflib
import os
import re
import shutil
import sys
import time
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # pragma: no cover - Python < 3.11
    sys.exit("нужен Python 3.11+ (tomllib)")

HOME = Path.home()
ROOT = Path(__file__).resolve().parent
TOKENS_PATH = ROOT / "tokens.toml"
BACKUP_ROOT = Path.home() / ".cache" / "x11-theme-backups"

KITTY_DIR = HOME / ".config" / "kitty"
KITTY_CONF = KITTY_DIR / "kitty.conf"
KITTY_THEME = KITTY_DIR / "theme.conf"

GTK4_DIR = HOME / ".config" / "gtk-4.0"
GTK4_CSS = GTK4_DIR / "gtk.css"
GTK4_THEME = GTK4_DIR / "fluent-dark.css"

GTK3_CSS = HOME / ".config" / "gtk-3.0" / "gtk.css"

QT5_DIR = HOME / ".config" / "qt5ct"
QT5_CONF = QT5_DIR / "qt5ct.conf"
QT5_COLOR = QT5_DIR / "colors" / "Vesper.conf"

QT6_DIR = HOME / ".config" / "qt6ct"
QT6_CONF = QT6_DIR / "qt6ct.conf"
QT6_COLOR = QT6_DIR / "colors" / "Vesper.conf"

DEFINE_RE = re.compile(
    r"^(@define-color\s+)([A-Za-z0-9_\-]+)(\s+)([^;\n]+)(;)", re.MULTILINE
)
HEX_RE = re.compile(r"#([0-9a-fA-F]{6})\b")

# Ключи kitty, которые теперь живут в theme.conf.
KITTY_COLOR_KEYS = {
    "background", "foreground", "selection_background", "selection_foreground",
    "cursor", "cursor_text_color", "url_color",
    "active_tab_background", "active_tab_foreground",
    "inactive_tab_background", "inactive_tab_foreground", "tab_bar_background",
} | {"color%d" % i for i in range(16)}

# Порядок QPalette::ColorRole в Qt 5.15 (и Qt 6): 22 роли.
QT_ROLE_ORDER = [
    "Window", "Background", "WindowText", "Foreground",
    "Base", "AlternateBase", "ToolTipBase", "ToolTipText",
    "Text", "PlaceholderText", "Button", "ButtonText",
    "BrightText", "Link", "LinkVisited", "Highlight",
    "HighlightedText", "Light", "Midlight", "Dark", "Mid", "Shadow",
]


def load_tokens():
    with open(TOKENS_PATH, "rb") as fh:
        return tomllib.load(fh)


def flatten(tokens):
    flat = dict(tokens["base"])
    for key, value in tokens["ansi"].items():
        flat["ansi.%s" % key] = value
    return {k: v.lower() for k, v in flat.items()}


class Theme:
    def __init__(self, tokens):
        self.tokens = tokens
        self.flat = flatten(tokens)
        self.legacy = {k.lower(): v.lower() for k, v in tokens["gtk"]["legacy"].items()}

    def resolve(self, value):
        """Имя токена -> #hex, готовый цвет возвращается как есть."""
        value = value.strip()
        if value.startswith("#"):
            return value.lower()
        if value in self.flat:
            return self.flat[value]
        raise KeyError("неизвестный токен: %s" % value)

    def hex6(self, value):
        return self.resolve(value).lstrip("#").lower()

    # ── генераторы содержимого ───────────────────────────────────────
    def kitty_theme(self):
        out = [
            "# Сгенерировано x11-tools/theme/gen.py из theme/tokens.toml.",
            "# Правки здесь будут перезаписаны; меняйте токены.",
            "",
        ]
        for key in ("background", "foreground", "selection_background",
                    "selection_foreground", "cursor", "cursor_text_color",
                    "url_color"):
            out.append("%-22s %s" % (key, self.resolve(self.tokens["kitty"][key])))
        out.append("")
        for i in range(16):
            out.append("%-7s %s" % ("color%d" % i, self.flat["ansi.%d" % i]))
        out.append("")
        for key in ("active_tab_background", "active_tab_foreground",
                    "inactive_tab_background", "inactive_tab_foreground",
                    "tab_bar_background"):
            out.append("%-22s %s" % (key, self.resolve(self.tokens["kitty"][key])))
        return "\n".join(out) + "\n"

    def kitty_conf(self, text):
        lines = text.splitlines(keepends=True)
        has_include = any(line.strip() == "include theme.conf" for line in lines)
        kept = []
        for line in lines:
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                kept.append(line)
                continue
            key = stripped.split()[0]
            if key in KITTY_COLOR_KEYS:
                continue
            kept.append(line)
        if has_include:
            return "".join(kept)
        head = [
            "# Цвета (background, color0..15, вкладки) — в theme.conf:\n",
            "# генерируется theme/gen.py из theme/tokens.toml.\n",
            "include theme.conf\n",
            "\n",
        ]
        return "".join(head + kept)

    def gtk4_css(self, text):
        named = {k: self.resolve(v) for k, v in self.tokens["gtk4"]["named"].items()}

        def sub(m):
            name = m.group(2)
            if name in named:
                return "%s%s%s%s%s" % (m.group(1), name, m.group(3), named[name], m.group(5))
            return m.group(0)

        text = DEFINE_RE.sub(sub, text)
        return self.recolor(text)[0]

    def recolor(self, text):
        """Меняет старую сине-серую рампу на нейтральную. Возвращает (текст, замены)."""
        count = 0

        def sub(m):
            nonlocal count
            hexval = m.group(1).lower()
            if hexval in self.legacy:
                count += 1
                return "#" + self.legacy[hexval]
            return m.group(0)

        text = HEX_RE.sub(sub, text)

        for src, dst in self.legacy.items():
            r, g, b = (int(src[i:i + 2], 16) for i in (0, 2, 4))
            dr, dg, db = (int(dst[i:i + 2], 16) for i in (0, 2, 4))
            pattern = re.compile(
                r"(rgba?\(\s*)%d\s*,\s*%d\s*,\s*%d(?=\s*[,)])" % (r, g, b)
            )
            text, n = pattern.subn(r"\g<1>%d, %d, %d" % (dr, dg, db), text)
            count += n
        return text, count

    def qt_scheme(self):
        roles = self.tokens["qt"]["roles"]
        mix = float(self.tokens["qt"].get("disabled_mix", 0.55))
        bg = self.hex6("bg")

        active, disabled = [], []
        for role in QT_ROLE_ORDER:
            if role not in roles:
                raise KeyError("в [qt.roles] нет роли %s" % role)
            color = self.hex6(roles[role])
            active.append("#ff" + color)
            disabled.append("#ff" + blend(color, bg, mix))

        return (
            "[ColorScheme]\n"
            "active_colors=%s\n"
            "inactive_colors=%s\n"
            "disabled_colors=%s\n"
        ) % (", ".join(active), ", ".join(active), ", ".join(disabled))

    def firefox_css(self):
        lines = [
            "/* Сгенерировано x11-tools/theme/gen.py из theme/tokens.toml.",
            "   Не править: правьте токены и перезапускайте генератор. */",
            ":root {",
        ]
        for item in self.tokens["firefox"]["vars"]:
            value = item["value"].strip()
            if value in self.flat:
                value = self.flat[value]
            elif "(" not in value and not value.startswith("#"):
                raise KeyError("неизвестный токен или значение: %s" % value)
            lines.append("  %s: %s !important;" % (item["name"], value))
        lines.append("}")
        lines.append("")
        lines.append("/* пустой холст: about:blank без своего фона */")
        lines.append('@-moz-document url("about:blank") {')
        lines.append("  html, body {")
        lines.append("    background-color: %s !important;"
                     % self.resolve(self.tokens["firefox"]["canvas"]))
        lines.append("  }")
        lines.append("}")
        return "\n".join(lines) + "\n"

    def firefox_custom(self, text):
        if 'vesper-palette.css' in text:
            return text
        return '@import url("vesper-palette.css");\n' + text

    def firefox_content(self, text):
        """userContent.css: наш импорт последним в блоке @import.

        Контент — отдельный документ: переменные userChrome.css туда не
        попадают, поэтому палитру нужно подключать и здесь.
        """
        if "vesper-palette.css" in text:
            return text
        lines = text.splitlines(keepends=True)
        last_import = -1
        for i, line in enumerate(lines):
            stripped = line.strip()
            if stripped.startswith("@import"):
                last_import = i
            elif stripped and not stripped.startswith(("@namespace", "/*")):
                break
        import_line = '@import url("vesper-palette.css");\n'
        if last_import >= 0:
            lines.insert(last_import + 1, import_line)
            return "".join(lines)
        return import_line + text


def blend(color, toward, t):
    """Смешать #hex с #hex: t=0 — color, t=1 — toward."""
    a = [int(color[i:i + 2], 16) for i in (0, 2, 4)]
    b = [int(toward[i:i + 2], 16) for i in (0, 2, 4)]
    out = [round(x * (1 - t) + y * t) for x, y in zip(a, b)]
    return "%02x%02x%02x" % tuple(out)


def set_ini(text, section, key, value):
    """Правит один ключ в INI-файле, остальные строки не трогает."""
    lines = text.splitlines()
    in_section = False
    section_seen = False
    key_done = False
    out = []
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_section and not key_done:
                out.append("%s=%s" % (key, value))
                key_done = True
            in_section = stripped == "[%s]" % section
            if in_section:
                section_seen = True
            out.append(line)
            continue
        if in_section and "=" in stripped:
            name = stripped.split("=", 1)[0].strip()
            if name == key:
                out.append("%s=%s" % (key, value))
                key_done = True
                continue
        out.append(line)
    if in_section and not key_done:
        out.append("%s=%s" % (key, value))
        key_done = True
    if not section_seen:
        out.append("[%s]" % section)
        out.append("%s=%s" % (key, value))
    return "\n".join(out) + "\n"


def read(path):
    return path.read_text(encoding="utf-8")


def plan(theme):
    """Список (path, новое содержимое, описание)."""
    changes = []

    def add(path, content, desc):
        old = read(path) if path.exists() else None
        if old != content:
            changes.append((path, content, desc))

    add(KITTY_THEME, theme.kitty_theme(), "colors из токенов")
    add(KITTY_CONF, theme.kitty_conf(read(KITTY_CONF)), "include theme.conf, цвета убраны")

    gtk4 = theme.gtk4_css(read(GTK4_CSS))
    add(GTK4_CSS, gtk4, "именованные цвета + перекраска")

    theme_css, n = theme.recolor(read(GTK4_THEME))
    add(GTK4_THEME, theme_css, "перекраска рампы Fluent (%d)" % n)

    gtk3, n3 = theme.recolor(read(GTK3_CSS))
    add(GTK3_CSS, gtk3, "перекраска рампы (%d)" % n3)

    add(QT5_COLOR, theme.qt_scheme(), "схема Qt5")
    qt5 = set_ini(read(QT5_CONF), "Appearance", "color_scheme_path", str(QT5_COLOR))
    qt5 = set_ini(qt5, "Appearance", "custom_palette", "true")
    add(QT5_CONF, qt5, "color_scheme_path -> Vesper, custom_palette=true")

    add(QT6_COLOR, theme.qt_scheme(), "схема Qt6")
    if QT6_CONF.exists():
        qt6 = set_ini(read(QT6_CONF), "Appearance", "color_scheme_path", str(QT6_COLOR))
        qt6 = set_ini(qt6, "Appearance", "custom_palette", "true")
    else:
        qt6 = "[Appearance]\ncolor_scheme_path=%s\ncustom_palette=true\n" % QT6_COLOR
    add(QT6_CONF, qt6, "схема Qt6 (qt6ct не установлен — на будущее)")

    chrome = HOME / ".mozilla" / "firefox" / theme.tokens["firefox"]["profile"] / "chrome"
    ff_css = chrome / "vesper-palette.css"
    ff_custom = chrome / "customChrome.css"
    if not chrome.is_dir():
        raise SystemExit("нет каталога профиля Firefox: %s" % chrome)
    add(ff_css, theme.firefox_css(), "переменные chrome")
    add(ff_custom, theme.firefox_custom(read(ff_custom)), "@import vesper-palette.css")

    profile = chrome.parent
    ff_content = chrome / "userContent.css"
    content_old = read(ff_content) if ff_content.exists() else ""
    add(ff_content, theme.firefox_content(content_old),
        "@import vesper-palette.css (new tab и about:*)")

    return changes


def check_shell(theme):
    path = HOME / theme.tokens["shell"]["theme_file"]
    if not path.exists():
        return ["shell: нет %s" % path]
    text = read(path)
    problems = []
    if theme.tokens["shell"]["panel_rgba"] not in text:
        problems.append("shell: панель не %s" % theme.tokens["shell"]["panel_rgba"])
    if theme.tokens["shell"]["accent_rgb"] not in text:
        problems.append("shell: нет янтарного акцента %s" % theme.tokens["shell"]["accent_rgb"])
    return problems


def short_diff(old, new, limit=60):
    old_lines = old.splitlines(keepends=True)
    new_lines = new.splitlines(keepends=True)
    diff = list(difflib.unified_diff(old_lines, new_lines, "было", "стало", n=1))
    if len(diff) > limit:
        diff = diff[:limit] + ["… (дифф обрезан)\n"]
    return "".join(diff)


def backup(paths):
    stamp = time.strftime("%Y%m%d-%H%M%S")
    target = BACKUP_ROOT / stamp
    target.mkdir(parents=True, exist_ok=True)
    names = []
    for path in paths:
        flat = str(path).replace("/", "__")
        shutil.copy2(path, target / flat)
        names.append(target / flat)
    return target, names


def write_atomic(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(content, encoding="utf-8")
    if path.exists():
        shutil.copymode(path, tmp)
    os.replace(tmp, path)


def main():
    parser = argparse.ArgumentParser(description="Генератор темы Vesper")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--apply", action="store_true", help="записать изменения")
    group.add_argument("--check", action="store_true", help="код 1, если есть расхождения")
    args = parser.parse_args()

    theme = Theme(load_tokens())
    changes = plan(theme)
    problems = check_shell(theme)

    if args.check:
        for path, _, desc in changes:
            print("расходится: %s (%s)" % (path, desc))
        for problem in problems:
            print(problem)
        return 1 if changes or problems else 0

    if not changes:
        print("всё уже соответствует токенам: %s" % TOKENS_PATH)
    for path, content, desc in changes:
        old = read(path) if path.exists() else ""
        print("=" * 70)
        print("%s  [%s]" % (path, desc))
        if path.exists():
            print(short_diff(old, content))
        else:
            print(content if len(content) < 2000 else "(новый файл)")

    for problem in problems:
        print("! " + problem)

    if not args.apply:
        print("\nСухой прогон. Записать: python3 theme/gen.py --apply")
        return 0

    if changes:
        target, names = backup([p for p, _, _ in changes if p.exists()])
        for path, content, _ in changes:
            write_atomic(path, content)
        print("\nЗаписано файлов: %d. Бэкап: %s" % (len(changes), target))
        print("Перезапустить: nautilus -q; kitty; Firefox; Qt-приложения.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
