#!/usr/bin/env bash
# nautilus-menu — убирает лишние пункты из меню GNOME Files.
#
# Пункты описаны в GtkBuilder-разметке, вкомпилированной в /usr/bin/nautilus
# (ресурсы .gresource.nautilus, текст хранится без сжатия). У каждого пункта
# есть action и hidden-when="action-disabled"; GTK при этом атрибуте скрывает
# пункт, у которого действие не найдено (gtkmenutrackeritem.c: «visibility will
# be FALSE forever»). Поэтому скрипт заменяет имя действия на несуществующее —
# ровно та же длина, сдвигов нет, ELF остаётся валидным.
#
# Список в PATCHES ниже (пары old:new одинаковой длины):
#   view.send-email       → view.no-send-ml       «Отправить по эл. почте…»
#   view.visible-columns  → view.visible-columnz  «Видимые столбцы» (оба места)
#
# Thunderbird, mailto:, «Открыть с помощью», выбор столбцов мышью в шапке
# списка — не затрагиваются. Обновление пакета возвращает оригинал: запустить
# снова (APT-hook — см. README).
#
#   sudo ./nautilus-menu/patch.sh            убрать пункты
#   ./nautilus-menu/patch.sh --check         0 — всё убрано, 1 — что-то на месте
#   sudo ./nautilus-menu/patch.sh --revert   вернуть пункты
#
# Для теста на копии: NAUTILUS_BIN=/tmp/nautilus.bin NAUTILUS_BIN_BAK=/tmp/bak ...

set -euo pipefail

BIN=${NAUTILUS_BIN:-/usr/bin/nautilus}
BAK=${NAUTILUS_BIN_BAK:-/root/nautilus.bin.orig}

# old:new — строки одинаковой длины
PATCHES=(
    "view.send-email:view.no-send-ml"
    "view.visible-columns:view.visible-columnz"
)

# Разметку, где живут пункты, проверяем после замены — заодно это проверка,
# что секция ресурса не испорчена.
UI_RESOURCES=(
    /org/gnome/nautilus/ui/nautilus-files-view-context-menus.ui
    /org/gnome/nautilus/ui/nautilus-view-controls.ui
)

die() { echo "ошибка: $*" >&2; exit 1; }

# Состояние одного пункта: applied | missing | unknown
# (applied — новое имя есть, старое нет; missing — наоборот;
#  unknown — ни того, ни другого, значит сборка другая).
state_of() { # $1 — old
    local old=$1 ref=$BIN
    if grep -aqF -- "$old" "$ref"; then echo missing
    else
        local pair
        for pair in "${PATCHES[@]}"; do
            if [[ "${pair%%:*}" == "$old" ]] && grep -aqF -- "${pair#*:}" "$ref"; then
                echo applied
                return
            fi
        done
        echo unknown
    fi
}

# Атомарная правка файла: все замены за один проход, новый inode + rename,
# поэтому работает и при запущенном Nautilus (старый процесс живёт дальше).
rewrite_binary() { # $1 — apply|revert
    NAUTILUS_MENU_MODE=$1 python3 - "$BIN" "${PATCHES[@]}" <<'PY'
import os
import sys
import tempfile

path, mode = sys.argv[1], os.environ["NAUTILUS_MENU_MODE"]
pairs = [a.split(":", 1) for a in sys.argv[2:]]

with open(path, "rb") as f:
    data = f.read()

plan = []
for old, new in pairs:
    old, new = old.encode(), new.encode()
    if len(old) != len(new):
        sys.exit("длины строк различаются: %r / %r" % (old, new))
    src, dst = (old, new) if mode == "apply" else (new, old)
    src_n, dst_n = data.count(src), data.count(dst)
    if src_n and dst_n:
        sys.exit("в файле одновременно %r и %r — состояние неясное" % (src, dst))
    if src_n:
        plan.append((src, dst))

if not plan:
    print("нечего менять")
    sys.exit(0)

st = os.stat(path)
fd, tmp = tempfile.mkstemp(prefix=".nautilus-menu.", dir=os.path.dirname(path))
try:
    for src, dst in plan:
        data = data.replace(src, dst)
        print("заменено: %s → %s" % (src.decode(), dst.decode()))
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.chmod(tmp, st.st_mode & 0o7777)
    os.chown(tmp, st.st_uid, st.st_gid)
    os.replace(tmp, path)
except BaseException:
    if os.path.exists(tmp):
        os.unlink(tmp)
    raise
PY
}

verify() { # $1 — apply|revert
    local expect_old=0 pair
    command -v gresource >/dev/null 2>&1 \
        || die "нужен gresource (пакет libglib2.0-bin)"
    for pair in "${PATCHES[@]}"; do
        if [[ "$1" == revert ]]; then
            grep -aqF -- "${pair%%:*}" "$BIN" || die "после отката нет строки ${pair%%:*}"
        else
            if grep -aqF -- "${pair%%:*}" "$BIN"; then
                die "после патча в бинарнике осталась строка ${pair%%:*}"
            fi
        fi
    done
    local res
    for res in "${UI_RESOURCES[@]}"; do
        gresource extract "$BIN" "$res" >/dev/null \
            || die "ресурс $res не читается — бинарник повреждён"
    done
    echo "разметка и ресурсы проверены"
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
        echo "Nautilus остановлен — окно открой заново, изменения применятся при запуске"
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
    rc=0
    for pair in "${PATCHES[@]}"; do
        case "$(state_of "${pair%%:*}")" in
            applied) echo "убран:   ${pair%%:*}" ;;
            missing) echo "на месте: ${pair%%:*}"; rc=1 ;;
            *)       echo "неизвестно: ${pair%%:*} (другая сборка)"; rc=1 ;;
        esac
    done
    exit $rc
fi

[[ $EUID -eq 0 ]] || die "нужен root: sudo $0"

applied=0
missing=0
for pair in "${PATCHES[@]}"; do
    case "$(state_of "${pair%%:*}")" in
        applied) applied=$((applied + 1)) ;;
        missing) missing=$((missing + 1)) ;;
        *) die "в $BIN нет ни ${pair%%:*}, ни ${pair#*:} — другая версия сборки" ;;
    esac
done

if [[ "$mode" == revert ]]; then
    (( applied )) || { echo "не пропатчено — возвращать нечего"; exit 0; }
    rewrite_binary revert
    verify revert
    restart_nautilus
    exit 0
fi

(( missing )) || { echo "уже убрано: $BIN (ничего не делаю)"; exit 0; }

if [[ ! -f "$BAK" ]]; then
    install -m755 "$BIN" "$BAK"
    echo "бэкап бинарника: $BAK (nautilus $(dpkg-query -W -f='${Version}' nautilus 2>/dev/null || echo '?'))"
fi

rewrite_binary apply
verify apply
restart_nautilus
