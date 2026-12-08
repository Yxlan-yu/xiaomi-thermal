#!/system/bin/sh
MODDIR=${0%/*}
[ -x "$MODDIR/scripts/joyose.sh" ] || exit 0

i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$i" -lt 90 ]; do
  sleep 2
  i=$((i + 1))
done

i=0
while [ "$i" -lt 12 ]; do
  if "$MODDIR/scripts/joyose.sh" apply >>"$MODDIR/log.txt" 2>&1; then
    break
  fi
  i=$((i + 1))
  sleep 5
done
exit 0
