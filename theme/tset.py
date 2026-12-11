#!/usr/bin/env python3
"""theme-tset — проставить одно значение темы и перегенерировать конфиги.

Меню «Тема» в Настройках GNOME (патч gnome-control-center) дёргает эту
утилиту точно так же, как панель звука дёргает micmon: панель только
передаёт желаемое значение, вся работа с `tokens.toml` и генераторами —
здесь.

    theme-tset get                 текущее состояние (key=value, проценты)
    theme-tset glass on|off        стекло: alpha + blur в Blur my Shell
    theme-tset set window 88       прозрачность окон (и шапки), процент
    theme-tset set terminal 90     прозрачность kitty
    theme-tset set panel 72        прозрачность панели GNOME Shell

Значения — проценты непрозрачности (50…100), как в ползунках Настроек;
дробное значение 0.5…1.0 тоже принимается. После записи вызываются
генераторы темы (`gen.py`, `settings.py`), поэтому `make theme` вручную
не нужен. Текст заметок в `tokens.toml` сохраняется.
"""

import glob
import os
import re
import subprocess
import sys

HERE = None
TOKENS = None


def locate_theme_dir():
    """Каталог темы: рядом со скриптом, ~/x11-tools/theme или GNOME_TOOLS_THEME.

    Скрипт ставится в ~/.local/bin/theme-tset, поэтому tokens.toml ищется
    не только рядом с исполняемым файлом.
    """
    candidates = []
    env = os.environ.get("GNOME_TOOLS_THEME")
    if env:
        candidates.append(env)
    candidates.append(os.path.dirname(os.path.realpath(__file__)))
    candidates.append(os.path.expanduser("~/x11-tools/theme"))
    for candidate in candidates:
        if os.path.isfile(os.path.join(candidate, "tokens.toml")):
            return candidate
    return None

# Прозрачность окон в шапке держим равной окну: иначе на стыке видна ступенька.
ALPHA_KEYS = {
    "window": ("window", "chrome"),
    "terminal": ("terminal",),
    "panel": ("panel",),
}

# Что меняет общий переключатель «Стекло»: панель у него своя (прозрачность
# панели задаётся отдельным ползунком, blur в Shell включается тем же тумблером).
GLASS_ALPHA = {
    "window": ("window", "chrome"),
    "terminal": ("terminal",),
}

BLUR_SCHEMA = "org.gnome.shell.extensions.blur-my-shell"
BLUR_KEYS = (
    ("applications", "blur"),
    ("panel", "blur"),
    ("dash-to-dock", "blur"),
)

# alpha -> проценты для ползунков; 1.0 = 100 %
ALPHA_ON = {"window": 0.92, "terminal": 0.94}


def die(message):
    print(f"theme-tset: {message}", file=sys.stderr)
    sys.exit(1)


def read_tokens():
    try:
        with open(TOKENS, encoding="utf-8") as handle:
            return handle.read().splitlines()
    except OSError as error:
        die(f"не читается {TOKENS}: {error}")


def write_tokens(lines):
    try:
        with open(TOKENS, "w", encoding="utf-8") as handle:
            handle.write("\n".join(lines) + "\n")
    except OSError as error:
        die(f"не пишется {TOKENS}: {error}")


def alpha_values(lines):
    """Значения ключей из секции [alpha] (только она нас интересует)."""
    values = {}
    section = None
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1]
            continue
        if section != "alpha":
            continue
        match = re.match(r"^\s*([a-z_]+)\s*=\s*([0-9.]+)", line)
        if match:
            values[match.group(1)] = float(match.group(2))
    return values


def parse_percent(text):
    try:
        number = float(text)
    except ValueError:
        die(f"не число: {text}")
    if number <= 1.0:
        number *= 100.0
    if not 50.0 <= number <= 100.0:
        die(f"значение вне 50…100 %: {text}")
    return round(number / 100.0, 2)


def set_alpha(lines, key, value):
    """Правит строки секции [alpha]; заметки и выравнивание сохраняются."""
    pattern = re.compile(r"^(\s*(?:window|chrome|terminal|panel)\s*=\s*)([0-9.]+)(.*)$")
    out = []
    section = None
    changed = 0
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1]
            out.append(line)
            continue
        if section == "alpha":
            match = pattern.match(line)
            if match and match.group(1).split("=")[0].strip() == key:
                # Два знака: 0.92 → 0.90, колонка комментариев не «пляшет».
                out.append(f"{match.group(1)}{value:.2f}{match.group(3)}")
                changed += 1
                continue
        out.append(line)
    if changed == 0:
        die(f"в [alpha] нет ключа {key}")
    return out


def run(args):
    return subprocess.run(args, cwd=HERE, capture_output=True, text=True)


def regenerate():
    for script in ("gen.py", "settings.py"):
        result = run([sys.executable, os.path.join(HERE, script), "--apply"])
        if result.returncode != 0:
            message = (result.stderr or result.stdout).strip()
            die(f"{script} упал: {message}")


def blur_schemadir():
    pattern = os.path.expanduser(
        "~/.local/share/gnome-shell/extensions/blur-my-shell@*/schemas"
    )
    found = sorted(glob.glob(pattern))
    return found[0] if found else None


def set_blur(enabled):
    schemadir = blur_schemadir()
    if schemadir is None:
        # Расширения нет — стекло всё равно включаем: alpha в токенах.
        print("theme-tset: Blur my Shell не найден, blur не переключаю", file=sys.stderr)
        return
    for schema, key in BLUR_KEYS:
        result = run([
            "gsettings", "--schemadir", schemadir,
            "set", f"{BLUR_SCHEMA}.{schema}", key, "true" if enabled else "false",
        ])
        if result.returncode != 0:
            message = (result.stderr or result.stdout).strip()
            print(f"theme-tset: {schema}.{key}: {message}", file=sys.stderr)


def reload_shell_theme():
    """Тема Shell перечитывается только переключением user-theme туда-обратно."""
    current = run(["gsettings", "get", "org.gnome.shell.extensions.user-theme", "name"])
    if current.returncode != 0:
        return
    name = current.stdout.strip().strip("'")
    if not name:
        return
    run(["gsettings", "set", "org.gnome.shell.extensions.user-theme", "name", ""])
    run(["gsettings", "set", "org.gnome.shell.extensions.user-theme", "name", name])


def print_state():
    values = alpha_values(read_tokens())
    window = values.get("window", 1.0)
    terminal = values.get("terminal", 1.0)
    panel = values.get("panel", 1.0)
    glass = 1 if window < 1.0 else 0
    print(f"glass={glass}")
    print(f"window={round(window * 100)}")
    print(f"terminal={round(terminal * 100)}")
    print(f"panel={round(panel * 100)}")


def main(argv):
    global HERE, TOKENS

    HERE = locate_theme_dir()
    if HERE is None:
        die("не найден каталог темы с tokens.toml (~/x11-tools/theme)")
    TOKENS = os.path.join(HERE, "tokens.toml")

    command = argv[1] if len(argv) > 1 else "get"

    if command == "get":
        print_state()
        return 0

    lines = read_tokens()

    if command == "glass":
        if len(argv) != 3 or argv[2] not in ("on", "off"):
            die("использование: theme-tset glass on|off")
        enabled = argv[2] == "on"
        for key, targets in GLASS_ALPHA.items():
            value = ALPHA_ON.get(key, 1.0) if enabled else 1.0
            for target in targets:
                lines = set_alpha(lines, target, value)
        write_tokens(lines)
        set_blur(enabled)
        regenerate()
        reload_shell_theme()
        return 0

    if command == "set":
        if len(argv) != 4 or argv[2] not in ALPHA_KEYS:
            die("использование: theme-tset set window|terminal|panel <процент>")
        key = argv[2]
        value = parse_percent(argv[3])
        for target in ALPHA_KEYS[key]:
            lines = set_alpha(lines, target, value)
        write_tokens(lines)
        regenerate()
        if key == "panel":
            reload_shell_theme()
        return 0

    die(f"неизвестная команда: {command}")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
