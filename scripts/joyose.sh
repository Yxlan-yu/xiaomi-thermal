#!/system/bin/sh
# Joyose Unleash core script.
# Works on Xiaomi/Redmi/POCO devices by probing Joyose data paths at runtime.

MODDIR=/data/adb/modules/joyose_unleash
CONF="$MODDIR/config.json"
BACKUP_DIR="$MODDIR/backup"
DB_ORIG="$BACKUP_DIR/teg_config.db"
LOG="$MODDIR/log.txt"

log() {
  printf '[%s] %s\n' "$(date '+%F %T')" "$*" >>"$LOG" 2>/dev/null
}

cfg_string() {
  [ -f "$CONF" ] || return 0
  grep -Eo "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" "$CONF" 2>/dev/null |
    head -n 1 | sed 's/.*"\([^"]*\)"$/\1/'
}

cfg_bool() {
  [ -f "$CONF" ] || return 1
  grep -Eo "\"$1\"[[:space:]]*:[[:space:]]*(true|false)" "$CONF" 2>/dev/null |
    head -n 1 | grep -q 'true'
}

find_db() {
  for p in \
    /data/data/com.xiaomi.joyose/databases/teg_config.db \
    /data/user/0/com.xiaomi.joyose/databases/teg_config.db \
    /data/user_de/0/com.xiaomi.joyose/databases/teg_config.db \
    /data_mirror/data_ce/null/0/com.xiaomi.joyose/databases/teg_config.db \
    /data_mirror/data_de/null/0/com.xiaomi.joyose/databases/teg_config.db; do
    if [ -f "$p" ]; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

find_sqlite() {
  if [ -x "$MODDIR/tools/sqlite3" ]; then
    echo "$MODDIR/tools/sqlite3"
    return 0
  fi
  if command -v sqlite3 >/dev/null 2>&1; then
    command -v sqlite3
    return 0
  fi
  for p in /system/bin/sqlite3 /system/xbin/sqlite3 /data/adb/modules/sqlite3/system/bin/sqlite3; do
    if [ -x "$p" ]; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

backup_db() {
  local db="$1"
  mkdir -p "$BACKUP_DIR" 2>/dev/null
  if [ ! -f "$DB_ORIG" ] && [ -f "$db" ]; then
    cp -f "$db" "$DB_ORIG" 2>/dev/null
    chmod 0644 "$DB_ORIG" 2>/dev/null
    log "Original teg_config.db backed up"
  fi
}

restore_internal() {
  local db="$1"
  if [ -f "$DB_ORIG" ] && [ -n "$db" ]; then
    cp -f "$DB_ORIG" "$db" 2>/dev/null
    chown system:system "$db" 2>/dev/null
    chmod 0660 "$db" 2>/dev/null
    log "Restored original teg_config.db"
  fi
  setprop persist.sys.sc_allow_conn 1 2>/dev/null
  am force-stop com.xiaomi.joyose >/dev/null 2>&1
}

mode() {
  local m
  m=$(cfg_string mode)
  [ -z "$m" ] && m=default
  echo "$m"
}

status() {
  local db sqlite backup cloud model
  db=$(find_db 2>/dev/null)
  sqlite=$(find_sqlite 2>/dev/null)
  [ -f "$DB_ORIG" ] && backup=true || backup=false
  cloud=$(getprop persist.sys.sc_allow_conn 2>/dev/null)
  [ -z "$cloud" ] && cloud=unset
  model=$(getprop ro.product.model 2>/dev/null)
  [ -z "$model" ] && model=unknown
  printf '{"mode":"%s","db":"%s","backup":%s,"sqlite":"%s","cloud":"%s","model":"%s"}\n' \
    "$(mode)" "$db" "$backup" "$sqlite" "$cloud" "$model"
}

apply() {
  local m db sqlite sqltmp maxfps
  m=$(mode)
  db=$(find_db 2>/dev/null)
  sqlite=$(find_sqlite 2>/dev/null)

  if [ -z "$db" ]; then
    log "ERROR: Joyose teg_config.db not found"
    return 1
  fi
  if [ -z "$sqlite" ]; then
    log "ERROR: sqlite3 binary not found"
    return 1
  fi
  if ! "$sqlite" "$db" "SELECT json_valid('{}');" >/dev/null 2>&1; then
    log "ERROR: bundled sqlite3 lacks JSON1 support"
    return 1
  fi

  if [ "$m" = "default" ]; then
    restore_internal "$db"
    log "Mode=default applied"
    return 0
  fi

  backup_db "$db"
  sqltmp="$MODDIR/.apply.sql"
  : >"$sqltmp"
  echo "BEGIN IMMEDIATE;" >>"$sqltmp"

  if cfg_bool unlockFps; then
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.novatek_extend_config.novatek_gex_fps_limit', json('{}')) WHERE json_valid(rule_content) = 1;
SQL
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.support_highfps_app',
  (SELECT json_group_array(
      CASE WHEN instr(value, ':') > 0
        THEN substr(value, 1, instr(value, ':') - 1) || ':' || COALESCE((SELECT max(value) FROM json_each(rule_content, '$.params.game_booster.support_display_refresh_rates')), 120)
        ELSE value END)
   FROM json_each(rule_content, '$.params.game_booster.support_highfps_app')))
WHERE json_valid(rule_content) = 1
  AND json_type(rule_content, '$.params.game_booster.support_highfps_app') = 'array';
SQL
  fi

  if cfg_bool clearDynamicFps; then
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.dynamic_fps_global.dynamic_fps', '10:0') WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.dynamic_fps_global.dynamic_fps_M', '10:0') WHERE json_valid(rule_content) = 1;
SQL
  fi

  if cfg_bool disableQFPS; then
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.qfps_enable', json('false')) WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.QFPS_List', json('[]')) WHERE json_valid(rule_content) = 1;
SQL
  fi

  if cfg_bool relaxTgameThresh; then
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.recommend_tgame_thresh', '1000#999') WHERE json_valid(rule_content) = 1;
SQL
  fi

  if cfg_bool telemetryOff; then
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = json_set(rule_content, '$.header.index_enable', json('false')) WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = json_set(rule_content, '$.header.mqs_enable', json('false')) WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.monitor.monitor_enable', json('false')) WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.monitor.analytics_enable', json('false')) WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.booster_debug_log_collect_config.L3_jank_debug_log_enable', json('false')) WHERE json_valid(rule_content) = 1;
SQL
  fi

  if cfg_bool predownloadOff; then
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = json_set(rule_content, '$.params.game_booster.predownload_enable', json('false')) WHERE json_valid(rule_content) = 1;
SQL
  fi

  if [ "$m" = "performance" ]; then
    cat >>"$sqltmp" <<'SQL'
UPDATE rules SET rule_content = CASE WHEN json_extract(rule_content, '$.params.game_booster.PID_M') IS NOT NULL THEN json_set(rule_content, '$.params.game_booster.PID_M', json('{}')) ELSE rule_content END WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = CASE WHEN json_extract(rule_content, '$.params.game_booster.PID_T') IS NOT NULL THEN json_set(rule_content, '$.params.game_booster.PID_T', json('{}')) ELSE rule_content END WHERE json_valid(rule_content) = 1;
UPDATE rules SET rule_content = CASE WHEN json_extract(rule_content, '$.params.game_booster.novatek_extend_config.novatek_perf_policy_config') IS NOT NULL THEN json_set(rule_content, '$.params.game_booster.novatek_extend_config.novatek_perf_policy_config', json('{}')) ELSE rule_content END WHERE json_valid(rule_content) = 1;
SQL
  fi

  echo "COMMIT;" >>"$sqltmp"

  if ! "$sqlite" "$db" <"$sqltmp" >>"$LOG" 2>&1; then
    log "ERROR: SQLite patch failed"
    return 1
  fi
  rm -f "$sqltmp" 2>/dev/null

  chown system:system "$db" 2>/dev/null
  chmod 0660 "$db" 2>/dev/null

  if cfg_bool freezeCloud; then
    setprop persist.sys.sc_allow_conn 0 2>/dev/null
  else
    setprop persist.sys.sc_allow_conn 1 2>/dev/null
  fi
  am force-stop com.xiaomi.joyose >/dev/null 2>&1
  log "Mode=$m applied to $db"
}

restore() {
  local db
  db=$(find_db 2>/dev/null)
  restore_internal "$db"
  log "Restore requested"
}

restart() {
  am force-stop com.xiaomi.joyose >/dev/null 2>&1
  log "Joyose force-stopped"
}

case "$1" in
  mode) mode ;;
  status) status ;;
  apply) apply ;;
  restore) restore ;;
  restart) restart ;;
  *)
    echo "Usage: $0 {mode|status|apply|restore|restart}"
    exit 1
    ;;
esac
