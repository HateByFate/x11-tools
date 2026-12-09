#!/usr/bin/env bash
# nautilus-no-email — убирает из меню GNOME Files пункт «Отправить по эл. почте…».
#
# Пункт описан в GtkBuilder-разметке, вкомпилированной в /usr/bin/nautilus
# (ресурс /org/gnome/nautilus/ui/nautilus-files-view-context-menus.ui, секция
# ELF .gresource.nautilus, текст хранится без сжатия). Видимостью управляет
# action "view.send-email" + hidden-when="action-disabled".
#
# GTK при hidden-when="action-disabled" скрывает пункт, если действие не найдено
# (gtkmenutrackeritem.c: «visibility will be FALSE forever»). Поэтому скрипт
# меняет в разметке имя действия на несуществующее: "view.send-email" →
# "view.no-send-ml" — те же 15 байт, сдвигов нет, ELF остаётся валидным.
#
# Thunderbird, mailto:-ссылки и «Открыть с помощью» не затрагиваются: правится
# только один пункт меню. Обновление пакета nautilus возвращает оригинал —
# запустить снова (см. APT-hook в README).
#
#   sudo ./nautilus-no-email/patch.sh            убрать пункт
#   ./nautilus-no-email/patch.sh --check         0 — пункт убран, 1 — нет
#   sudo ./nautilus-no-email/patch.sh --revert   вернуть пункт
#
# Для теста на копии: NAUTILUS_BIN=/tmp/nautilus.bin NAUTILUS_BIN_BAK=/tmp/bak ...

set -euo pipefail

BIN=${NAUTILUS_BIN:-/usr/bin/nautilus}
BAK=${NAUTILUS_BIN_BAK:-/root/nautilus.bin.orig}
UI_PATH=/org/gnome/nautilus/ui/nautilus-files-view-context-menus.ui
OLD='view.send-email'
NEW='view.no-send-ml'

die() { echo "ошибка: $*" >&2; exit 1; }

# Атомарная замена одинаковых по длине строк в файле: новый inode + rename,
# поэтому работает и когда nautilus сейчас запущен (старый процесс живёт дальше).
replace_bytes() { # $1 — что меняем, $2 — на что
    OLD="$1" NEW="$2" python3 - "$BIN" <<'PY'
import os, sys, tempfile

path = sys.argv[1]
old = os.environ["OLD"].encode()
new = os.environ["NEW"].encode()

if len(old) != len(new):
    sys.exit("длины строк различаются — позиционная замена невозможна")

with open(path, "rb") as f:
    data = f.read()

found = data.count(old)
if found != 1:
    sys.exit("ожидалось ровно одно вхождение %r, найдено %d" % (old, found))
if data.count(new):
    sys.exit("строка %r уже присутствует в файле — отказываюсь" % (new,))

st = os.stat(path)
fd, tmp = tempfile.mkstemp(prefix=".nautilus-no-email.", dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "wb") as f:
        f.write(data.replace(old, new))
    os.chmod(tmp, st.st_mode & 0o7777)
    os.chown(tmp, st.st_uid, st.st_gid)
    os.replace(tmp, path)
except BaseException:
    if os.path.exists(tmp):
        os.unlink(tmp)
    raise
print("заменено: %s → %s" % (old.decode(), new.decode()))
PY
}

# Пункт действительно исчезнет: имя действия в разметке ресурса не совпадает
# с зарегистрированным.
verify() { # $1 — ожидаемое имя действия в разметке
    local want=$1
    command -v gresource >/dev/null 2>&1 \
        || die "нужен gresource (пакет libglib2.0-bin)"
    gresource extract "$BIN" "$UI_PATH" | grep -q ">$want<" \
        || die "в разметке ресурса нет строки $want — патч не применился"
    echo "разметка проверена: $want"
}

is_patched() {
    grep -aqF -- "$NEW" "$BIN" && ! grep -aqF -- "$OLD" "$BIN"
}

restart_nautilus() {
    local user="${SUDO_USER:-}" uid bus
    if [[ -z "$user" || "$user" == root ]]; then
        echo "запусти Nautilus заново: nautilus -q"
        return 0
    fi
    uid=$(id -u "$user")
    bus="unix:path=/run/user/$uid/bus"
    # nautilus -q возвращает 255 даже при успешном выходе — судим по процессу.
    sudo -u "$user" env DBUS_SESSION_BUS_ADDRESS="$bus" nautilus -q >/dev/null 2>&1 || true
    if pgrep -u "$user" -x nautilus >/dev/null 2>&1; then
        echo "перезапусти Nautilus вручную: nautilus -q"
    else
        echo "Nautilus остановлен — окно открой заново, пункт пропадёт при запуске"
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

[[ -f "$BIN" ]] || die "нет файла $BIN"

if [[ "$mode" == check ]]; then
    if is_patched; then
        echo "пункт «Отправить по эл. почте…» убран ($BIN)"
        exit 0
    fi
    echo "пункт на месте ($BIN)"
    exit 1
fi

[[ $EUID -eq 0 ]] || die "нужен root: sudo $0"

if [[ "$mode" == revert ]]; then
    if ! is_patched; then
        echo "не пропатчено — возвращать нечего"
        exit 0
    fi
    replace_bytes "$NEW" "$OLD"
    verify "$OLD"
    restart_nautilus
    exit 0
fi

if is_patched; then
    echo "уже убрано: $BIN (ничего не делаю)"
    exit 0
fi
grep -aqF -- "$OLD" "$BIN" \
    || die "в $BIN нет строки $OLD — другая версия сборки, патч не применим"

if [[ ! -f "$BAK" ]]; then
    install -m755 "$BIN" "$BAK"
    echo "бэкап бинарника: $BAK (nautilus $(dpkg-query -W -f='${Version}' nautilus 2>/dev/null || echo '?'))"
fi

replace_bytes "$OLD" "$NEW"
verify "$NEW"
restart_nautilus
