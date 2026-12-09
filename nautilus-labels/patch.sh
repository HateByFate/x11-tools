#!/usr/bin/env bash
# nautilus-labels — подпись «Отправить в корзину» → «Удалить» в меню GNOME Files.
#
# Nautilus привязывает домен переводов к /usr/share/locale на этапе сборки,
# поэтому LANGUAGE/TEXTDOMAINDIR не помогают — правим сам nautilus.mo.
# Скрипт идемпотентный: ищет запись msgid "Mo_ve to Trash" (это именно пункт
# контекстного меню; "Move to Trash" с msgctxt "shortcut window" — окно клавиш,
# его не трогаем) и ставит ей нужный msgstr. Оригинал один раз копируется
# в /root/nautilus.mo.orig как бэкап для --revert.
#
#   sudo ./nautilus-labels/patch.sh            применить патч
#   ./nautilus-labels/patch.sh --check         код 0 — пропатчено, 1 — нет
#   sudo ./nautilus-labels/patch.sh --revert   вернуть оригинал из бэкапа
#
# После обновления nautilus файл перезаписывается свежим переводом — патч
# нужно применить снова (см. README: APT-hook или запуск руками).

set -euo pipefail

MO=/usr/share/locale/ru/LC_MESSAGES/nautilus.mo
BAK=/root/nautilus.mo.orig
MSGID='Mo_ve to Trash'
NEW="msgstr \"_Удалить\""

die() { echo "ошибка: $*" >&2; exit 1; }

need_tools() {
    command -v msgunfmt >/dev/null 2>&1 && command -v msgfmt >/dev/null 2>&1 \
        || die "нужен gettext (msgunfmt/msgfmt): sudo apt install gettext"
    command -v python3 >/dev/null 2>&1 || die "нужен python3"
}

# Печатает msgstr для MSGID из .mo (пусто, если записи нет).
msgstr_of() {
    export MSGID
    msgunfmt "$1" | python3 -c '
import os, sys
msgid = os.environ["MSGID"]
want = "msgid \"%s\"" % msgid
for block in sys.stdin.read().split("\n\n"):
    lines = [l for l in block.splitlines() if l.strip()]
    if want in lines and not any(l.startswith("msgctxt") for l in lines):
        for l in lines:
            if l.startswith("msgstr"):
                print(l.strip())
                break
        break
'
}

# Меняет msgstr у записи MSGID в .po на месте.
patch_po() {
    MSGID="$MSGID" NEWMSGSTR="$NEW" python3 - "$1" <<'PY'
import os, sys

path = sys.argv[1]
msgid, new = os.environ["MSGID"], os.environ["NEWMSGSTR"]
blocks = open(path, encoding="utf-8").read().split("\n\n")
want = 'msgid "%s"' % msgid

for i, block in enumerate(blocks):
    lines = block.splitlines()
    stripped = [l for l in lines if l.strip()]
    if want not in stripped or any(l.startswith("msgctxt") for l in stripped):
        continue
    idx = [n for n, l in enumerate(lines) if l.startswith("msgstr")]
    if len(idx) != 1:
        sys.exit("запись %s: неожиданная структура msgstr (строк: %d)" % (msgid, len(idx)))
    n = idx[0]
    if lines[n].strip() == 'msgstr ""' and n + 1 < len(lines) and lines[n + 1].startswith('"'):
        sys.exit("запись %s: msgstr многострочный, %s не поддерживается" % (msgid, new))
    lines[n] = new
    blocks[i] = "\n".join(lines)
    open(path, "w", encoding="utf-8").write("\n\n".join(blocks))
    print("patched")
    break
else:
    sys.exit("в %s нет msgid \"%s\"" % (path, msgid))
PY
}

restart_nautilus() {
    # nautilus -q гасит все окна; делаем это от имени пользователя из sudo.
    local user="${SUDO_USER:-}" uid bus
    if [[ -z "$user" || "$user" == root ]]; then
        echo "перезапусти Nautilus вручную: nautilus -q"
        return 0
    fi
    uid=$(id -u "$user")
    bus="unix:path=/run/user/$uid/bus"
    # nautilus -q возвращает 255 даже при успешном выходе — судим по процессу.
    sudo -u "$user" env DBUS_SESSION_BUS_ADDRESS="$bus" nautilus -q >/dev/null 2>&1 || true
    if pgrep -u "$user" -x nautilus >/dev/null 2>&1; then
        echo "перезапусти Nautilus вручную: nautilus -q"
    else
        echo "Nautilus остановлен — открой окно заново, подпись применится при запуске"
    fi
}

mode=apply
case "${1:-}" in
    --check)  mode=check ;;
    --revert) mode=revert ;;
    -h|--help) awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
    "") ;;
    *) die "неизвестный аргумент: $1 (см. --help)" ;;
esac

need_tools
[[ -f "$MO" ]] || die "нет файла $MO"

current=$(msgstr_of "$MO")

case "$mode" in
check)
    if [[ "$current" == "$NEW" ]]; then
        echo "пропатчено: $MSGID → $NEW"
        exit 0
    fi
    echo "не пропатчено: $MSGID → ${current:-<нет записи>}"
    exit 1
    ;;
revert)
    [[ $EUID -eq 0 ]] || die "нужен root: sudo $0 --revert"
    [[ -f "$BAK" ]] || die "нет бэкапа $BAK — восстанавливать нечего"
    install -m644 "$BAK" "$MO"
    echo "восстановлен оригинал из $BAK"
    restart_nautilus
    exit 0
    ;;
esac

if [[ "$current" == "$NEW" ]]; then
    echo "уже пропатчено: $MSGID → $NEW (ничего не делаю)"
    exit 0
fi

[[ $EUID -eq 0 ]] || die "нужен root: sudo $0"

ver=$(dpkg-query -W -f='${Version}' nautilus 2>/dev/null || echo '?')
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

msgunfmt "$MO" -o "$tmp/nautilus.po"
patch_po "$tmp/nautilus.po" >/dev/null
msgfmt "$tmp/nautilus.po" -o "$tmp/nautilus.mo"

got=$(msgstr_of "$tmp/nautilus.mo")
[[ "$got" == "$NEW" ]] || die "собранный файл не содержит ожидаемой строки: $got"

if [[ ! -f "$BAK" ]]; then
    install -m644 "$MO" "$BAK"
    echo "бэкап оригинала: $BAK (nautilus $ver)"
fi

install -m644 "$tmp/nautilus.mo" "$MO"
echo "пропатчено: $MSGID → $NEW (nautilus $ver)"
restart_nautilus
