#!/system/bin/sh
# Maps the lifecycle verbs used by service.sh, Action and the GXR installer:
#   resume  -> start the boot worker without blocking service.sh
#   enable  -> apply now (booted) or start the worker (not booted)
#   disable -> restore stock and restart the camera services
#   status  -> delegate to action.sh
set -eu
MODDIR=${0%/*}
[ -d "$MODDIR" ] || MODDIR=.
. "$MODDIR/common.sh"
VERB=${1:-status}

detach_apply() {
  mkdir -p "$STATE" 2>/dev/null || true
  if command -v setsid >/dev/null 2>&1; then
    nohup setsid sh "$MODDIR/apply.sh" >>"$LOG" 2>&1 &
  else
    nohup sh "$MODDIR/apply.sh" >>"$LOG" 2>&1 &
  fi
}

case "$VERB" in
  resume)
    if [ -f "$MODDIR/disable" ] || [ -f "$MODDIR/remove" ]; then exit 0; fi
    detach_apply
    ;;
  enable)
    if [ -f "$MODDIR/remove" ]; then
      echo "DISABLED - Error: module is marked for removal"
      exit 1
    fi
    rm -f "$MODDIR/disable"
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; then
      # Let an in-flight boot worker finish, then apply synchronously so the
      # Action button can report a verified result.
      i=0
      while [ -d "$LOCK" ] && [ -d "/proc/$(cat "$LOCK/pid" 2>/dev/null || echo none)" ] && [ "$i" -lt 120 ]; do
        sleep 1
        i=$((i + 1))
      done
      exec sh "$MODDIR/apply.sh"
    fi
    detach_apply
    ;;
  disable)
    exec sh "$MODDIR/restore.sh"
    ;;
  status)
    exec sh "$MODDIR/action.sh" status
    ;;
  *)
    echo "DISABLED - Error: expected resume, enable, disable or status"
    exit 1
    ;;
esac
