#!/system/bin/sh
MODPATH=${MODPATH:-/data/adb/modules/joyose_unleash}

# Pick the bundled SQLite binary that matches the device ABI.
ABI=$(getprop ro.product.cpu.abi)
case "$ABI" in
  arm64-v8a)
    cp -f "$MODPATH/tools/sqlite3_arm64" "$MODPATH/tools/sqlite3"
    ;;
  armeabi-v7a|armeabi)
    cp -f "$MODPATH/tools/sqlite3_arm" "$MODPATH/tools/sqlite3"
    ;;
  *)
    # Fall back to arm64; KSU devices are overwhelmingly arm64.
    cp -f "$MODPATH/tools/sqlite3_arm64" "$MODPATH/tools/sqlite3"
    ;;
esac

chmod 0755 "$MODPATH/tools/sqlite3" 2>/dev/null
chmod 0755 "$MODPATH/scripts/joyose.sh" 2>/dev/null
chmod 0755 "$MODPATH/post-fs-data.sh" 2>/dev/null
chmod 0755 "$MODPATH/service.sh" 2>/dev/null
chmod 0755 "$MODPATH/uninstall.sh" 2>/dev/null

ui_print "- 小米温控: SQLite prepared for $ABI"
