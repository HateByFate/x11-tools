#!/bin/sh
# Проверка, что в системе стоит наша сборка mutter (+ourN) и пакеты зажаты.
# Код возврата 1, если что-то не так.
set -u

fail=0
ok() { printf '  ok    %s\n' "$1"; }
bad() { printf '  FAIL  %s\n' "$1"; fail=1; }

echo "mutter-custom:"

ver=$(dpkg-query -W -f='${Version}' libmutter-16-0 2>/dev/null || echo '—')
case "$ver" in
    *+our[0-9]*) ok "libmutter-16-0 $ver" ;;
    *)           bad "libmutter-16-0 $ver — это не наша сборка" ;;
esac

cver=$(dpkg-query -W -f='${Version}' mutter-common 2>/dev/null || echo '—')
if [ "$cver" = "$ver" ]; then
    ok "mutter-common $cver совпадает с libmutter"
else
    bad "mutter-common $cver ≠ libmutter $ver"
fi

bver=$(dpkg-query -W -f='${Version}' mutter-common-bin 2>/dev/null || echo '—')
if [ "$bver" = "$ver" ]; then
    ok "mutter-common-bin $bver совпадает с libmutter"
else
    bad "mutter-common-bin $bver ≠ libmutter $ver"
fi

# gir1.2-mutter-16 требует libmutter-16-0 ровно той же версии — если он
# остался стоковым, `apt-get -f install` сносит gnome-shell (2026-12-11).
gver=$(dpkg-query -W -f='${Version}' gir1.2-mutter-16 2>/dev/null || echo '—')
if [ "$gver" = "$ver" ]; then
    ok "gir1.2-mutter-16 $gver совпадает с libmutter"
else
    bad "gir1.2-mutter-16 $gver ≠ libmutter $ver — apt может снести gnome-shell"
fi

# Маркер патча в бинарнике: строковый литерал "kitty" из нашей ветки.
LIB=/usr/lib/x86_64-linux-gnu/libmutter-16.so.0
if [ -f "$LIB" ] && strings "$LIB" | grep -qx kitty; then
    ok "в libmutter есть литерал kitty (патч на месте)"
else
    bad "в $LIB нет литерала kitty — патча нет"
fi

for p in libmutter-16-0 mutter-common mutter-common-bin gir1.2-mutter-16; do
    if apt-mark showhold 2>/dev/null | grep -qx "$p"; then
        ok "$p на hold"
    else
        bad "$p не на hold — apt upgrade вернёт стоковый mutter"
    fi
done

if [ -f "$(dirname "$0")/BUILT" ]; then
    ok "BUILT: $(tr '\n' ' ' < "$(dirname "$0")/BUILT")"
else
    bad "нет mutter-custom/BUILT — не видно, что именно собрано"
fi

echo
if [ "$fail" = 0 ]; then
    echo "всё на месте"
else
    echo "есть расхождения"
fi
exit "$fail"
