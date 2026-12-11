#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Компонентный слой «Настроек» (X-7) -> блок @theme:settings-* в gtk.css.

Читает [settings] из theme/tokens.toml, подставляет значения в
theme/settings.css и дописывает готовый блок в ~/.config/gtk-4.0/gtk.css.
Блок управляемый: генератор заменяет его целиком, руками не правят.

  python3 theme/settings.py            # сухой прогон
  python3 theme/settings.py --apply    # записать (с бэкапом)
  python3 theme/settings.py --check    # код 1, если gtk.css разошёлся
"""

import argparse
import re
import sys
from pathlib import Path

import gen

ROOT = Path(__file__).resolve().parent
TEMPLATE = ROOT / "settings.css"

BEGIN = "/* @theme:settings-begin"
END = "/* @theme:settings-end */"
PLACEHOLDER_RE = re.compile(r"\{\{([a-zA-Z0-9_]+)\}\}")


def values_from_tokens(theme):
    settings = theme.tokens["settings"]
    colors = settings["colors"]
    type_ = settings["type"]
    metrics = settings["metrics"]
    motion = theme.tokens["motion"]

    values = {}
    for key, expr in colors.items():
        values[key] = theme.resolve(expr)

    values.update({
        "font_text": type_["text"],
        "font_display": type_["display"],
        "font_fallback": type_["fallback"],
        "font_body": type_["body"],
        "font_small": type_["small"],
        "font_group": type_["group"],
        "font_title": type_["title"],
        "font_display_lg": type_["display_lg"],
        "weight_regular": type_["w_regular"],
        "weight_medium": type_["w_medium"],
        "weight_semibold": type_["w_semibold"],
        "sidebar_width": metrics["sidebar_width"],
        "card_radius": metrics["card_radius"],
        "row_radius": metrics["row_radius"],
        "control_radius": metrics["control_radius"],
        "dialog_radius": metrics["dialog_radius"],
        "row_min_height": metrics["row_min_height"],
        "space_4": metrics["space_4"],
        "icon_circle": metrics["icon_circle"],
        "motion_fast": str(motion["fast_ms"]) if motion.get("enabled", True) else "0",
        "motion_base": str(motion["base_ms"]) if motion.get("enabled", True) else "0",
        "motion_ease": motion["ease"],
    })
    return values


def render(theme):
    values = values_from_tokens(theme)
    css = TEMPLATE.read_text(encoding="utf-8")

    def sub(match):
        key = match.group(1)
        if key not in values:
            raise KeyError("в settings.css неизвестный токен {{%s}}" % key)
        return values[key]

    css = PLACEHOLDER_RE.sub(sub, css).rstrip() + "\n"
    header = (
        BEGIN + " ─────────────────────────────────────────────\n"
        "   Сгенерировано theme/settings.py из theme/tokens.toml —\n"
        "   секция [settings] и шаблон theme/settings.css.\n"
        "   Правки внутри блока перезаписываются: меняйте токены\n"
        "   и делайте `make theme`.\n"
        "   ──────────────────────────────────────────────────────── */\n"
    )
    return header + css + "\n" + END + "\n"


def apply_block(text, block):
    start = text.find(BEGIN)
    if start < 0:
        if text and not text.endswith("\n"):
            text += "\n"
        return text + "\n" + block
    end = text.find(END, start)
    if end < 0:
        raise SystemExit("gtk.css: есть %s без %s" % (BEGIN, END))
    end += len(END)
    if text[end:end + 1] == "\n":
        end += 1
    return text[:start] + block + text[end:]


def main():
    parser = argparse.ArgumentParser(description="Слой «Настроек» (X-7)")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--apply", action="store_true", help="записать изменения")
    group.add_argument("--check", action="store_true", help="код 1, если есть расхождения")
    args = parser.parse_args()

    theme = gen.Theme(gen.load_tokens())
    block = render(theme)

    old = gen.read(gen.GTK4_CSS) if gen.GTK4_CSS.exists() else ""
    new = apply_block(old, block)

    if args.check:
        if old != new:
            print("расходится: %s (слой «Настройки»)" % gen.GTK4_CSS)
            print(gen.short_diff(old, new))
            return 1
        print("слой «Настройки» соответствует токенам")
        return 0

    if old == new:
        print("слой «Настройки» уже соответствует токенам: %s" % gen.TOKENS_PATH)
        return 0

    print("=" * 70)
    print("%s  [слой «Настройки»: токены + компоненты]" % gen.GTK4_CSS)
    print(gen.short_diff(old, new))

    if not args.apply:
        print("\nСухой прогон. Записать: python3 theme/settings.py --apply")
        return 0

    target, _ = gen.backup([gen.GTK4_CSS])
    gen.write_atomic(gen.GTK4_CSS, new)
    print("\nЗаписан блок @theme:settings-*. Бэкап: %s" % target)
    print("Перезапустить Настройки: pkill -f '^gnome-control-center'")
    return 0


if __name__ == "__main__":
    sys.exit(main())
