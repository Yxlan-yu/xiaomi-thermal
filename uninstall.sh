#!/system/bin/sh
MODDIR=${0%/*}
[ -x "$MODDIR/scripts/joyose.sh" ] || exit 0

"$MODDIR/scripts/joyose.sh" restore >>"$MODDIR/log.txt" 2>&1
setprop persist.sys.sc_allow_conn 1 2>/dev/null
am force-stop com.xiaomi.joyose >/dev/null 2>&1
exit 0
