#!/system/bin/sh
MODDIR=${0%/*}
[ -x "$MODDIR/scripts/joyose.sh" ] || exit 0

# Set the cloud-freeze property as early as possible.
# The actual DB patch runs in service.sh after boot completes.
MODE=$("$MODDIR/scripts/joyose.sh" mode 2>/dev/null)
case "$MODE" in
  default|"")
    setprop persist.sys.sc_allow_conn 1 2>/dev/null
    ;;
  *)
    setprop persist.sys.sc_allow_conn 0 2>/dev/null
    ;;
esac
exit 0
