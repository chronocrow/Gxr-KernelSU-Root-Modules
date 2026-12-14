#!/system/bin/sh
# Strict GXR Action contract:
#   no args / status -> report only, never toggle
#   on               -> explicit enable and apply
#   off              -> disable, restore, verify
# The last line is ENABLED, DISABLED - Waiting, or DISABLED - Error: ...
# GXR_UPDATE_STATE=STOCK is printed only after persist files match EFS.
set -eu
MODDIR=${0%/*}
[ -d "$MODDIR" ] || MODDIR=.
. "$MODDIR/common.sh"
MODE=${1:-status}

log() { printf '%s\n' "$*"; }
fail() {
  log "DISABLED - Error: $*"
  # Fail closed: a half-applied or uncertain patch must not be retried
  # automatically in the same boot.
  : >"$MODDIR/disable" 2>/dev/null || true
  exit 1
}

[ "$(id -u)" = 0 ] || fail "root required"
[ -f "$MODDIR/module.prop" ] || fail "not a module directory"

case "$MODE" in
  on|off|status) ;;
  *) fail "expected on, off or status" ;;
esac

# Status is read-only, so it may still report a damaged install. `on` refuses to
# run with altered payloads. `off` warns and restores anyway.
if [ "$MODE" != status ]; then
  if ! ( cd "$MODDIR" && sha256sum -c SHA256SUMS ) >/dev/null 2>&1; then
    [ "$MODE" = on ] && fail "module checksum failure"
    log "warning: module checksum failure; restoring stock anyway"
  fi
fi

case "$MODE" in
  status)
    cal=
    stock=1
    for n in $NAMES; do
      s=$(file_state "$n")
      case "$n" in
        *_SUB.json) cal="$cal SUB=$s" ;;
        *) cal="$cal main=$s" ;;
      esac
      [ "$s" = stock ] || stock=0
    done

    # Decide the final state before printing, so STOCK and the last line agree.
    stock_marker=0
    if [ -f "$MODDIR/disable" ]; then
      if [ "$stock" = 1 ] && [ ! -e "$APPLIED" ]; then
        stock_marker=1
        state="DISABLED - Waiting"
      else
        state="DISABLED - Error: restore pending; run action.sh off"
      fi
    else
      state="ENABLED"
    fi

    log "calibration:$cal"
    pid=$(composer_pid)
    if [ -n "$pid" ] &&
       [ "$(getprop init.svc.$COMPOSER 2>/dev/null)" = "running" ]; then
      log "composer: running (pid $pid)"
    else
      log "composer: not running"
    fi
    if marker_is_current "$APPLIED"; then
      log "applied this boot: yes"
    else
      log "applied this boot: no"
    fi

    # Keep the normal report short: only show the log when something failed.
    show_log=0
    if [ -e "$FAILED" ]; then
      log "last apply: failed"
      show_log=1
    fi
    case "$state" in
      "DISABLED - Error:"*) show_log=1 ;;
    esac
    if [ "$show_log" = 1 ]; then
      log "log: $LOG"
      log "--- last 10 log lines"
      tail -n 10 "$LOG" 2>/dev/null || true
    fi

    if [ "$stock_marker" = 1 ]; then
      log "GXR_UPDATE_STATE=STOCK"
    fi
    log "$state"
    ;;

  on)
    rm -f "$MODDIR/disable" "$FAILED"
    sh "$MODDIR/auto.sh" enable || fail "activation failed"
    exec sh "$MODDIR/action.sh" status
    ;;

  off)
    : >"$MODDIR/disable"
    sh "$MODDIR/auto.sh" disable || fail "restore failed"
    OUT=$(sh "$MODDIR/action.sh" status 2>&1 || true)
    log "$OUT"
    case "$OUT" in
      *"GXR_UPDATE_STATE=STOCK"*) exit 0 ;;
      *) fail "restoration not verified" ;;
    esac
    ;;
esac
