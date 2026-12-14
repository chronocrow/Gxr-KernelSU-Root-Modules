#!/system/bin/sh
# Strict GXR Action contract:
#   no args / status -> report only, never toggle
#   on               -> explicit enable and apply
#   off              -> disable, restore, verify
# The last line is ENABLED, DISABLED - Waiting, or DISABLED - Error: ...
# GXR_UPDATE_STATE=STOCK is printed only after the config copy matches /vendor.
set -eu
MODDIR=${0%/*}
[ -d "$MODDIR" ] || MODDIR=.
. "$MODDIR/common.sh"
MODE=${1:-status}

log() { printf '%s\n' "$*"; }
fail() {
  log "DISABLED - Error: $*"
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
    s=$(cfg_state)
    stock_marker=0
    if [ -f "$MODDIR/disable" ]; then
      if [ "$s" = stock ] && [ ! -e "$APPLIED" ]; then
        stock_marker=1
        state="DISABLED - Waiting"
      else
        state="DISABLED - Error: restore pending; run action.sh off"
      fi
    else
      state="ENABLED"
    fi

    log "config: $s"
    grep -E '^eye-tracking-(left|right)_camera_res ' "$CFG" 2>/dev/null | sed -E 's/ +/ /g' || true
    for pair in "$PROVIDER:$PROVIDER_PROC" "$PHOST:$PHOST_PROC"; do
      svc=${pair%%:*}
      proc=${pair#*:}
      pid=$(pidof "$proc" 2>/dev/null || true)
      if [ -n "$pid" ] && [ "$(getprop "init.svc.$svc" 2>/dev/null)" = "running" ]; then
        log "$svc: running (pid $pid)"
      else
        log "$svc: not running"
      fi
    done
    if marker_is_current "$APPLIED"; then
      log "applied this boot: yes"
      # The provider logs one frame count per camera per second.
      r=$(camera_rate 4)
      if [ -n "$r" ]; then
        log "eye cameras now: $r frames a second"
      else
        log "eye cameras now: no report (they run only with the headset on the head)"
      fi
    else
      log "applied this boot: no"
    fi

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
