#!/system/bin/sh
# Applies the IGC dither patch once per boot and restarts the composer. The
# persist copies are read by the display driver. Init rewrites them from the
# untouched EFS originals on every boot (android.hardware.perceptionhost.rc).
set -eu
MODDIR=${0%/*}
[ -d "$MODDIR" ] || MODDIR=.
. "$MODDIR/common.sh"

mkdir -p "$STATE" "$WORK" 2>/dev/null || exit 1
if [ ! -e "$STATE/boot" ]; then
  : >"$LOG" 2>/dev/null || true
  : >"$STATE/boot" 2>/dev/null || true
fi

# One apply at a time. apply.sh and restore.sh share this lock.
if ! take_lock; then
  say "another apply is active: nothing to do"
  exit 0
fi
# A signal must end the script, not just release the lock.
trap 'release_lock' EXIT
trap 'exit 1' INT TERM

[ -f "$MODDIR/disable" ] && { say "disabled: nothing to do"; exit 0; }
[ -f "$MODDIR/remove" ] && { say "marked for removal: nothing to do"; exit 0; }

until [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; do
  [ -f "$MODDIR/disable" ] && { say "disabled while waiting for boot: nothing to do"; exit 0; }
  sleep 2
done

if marker_is_current "$APPLIED"; then
  say "already applied for $(module_version) this boot: nothing to do"
  exit 0
fi
if [ -e "$APPLIED" ]; then
  old=$(marker_version "$APPLIED")
  say "re-applying for $(module_version) after ${old:-an older version}"
  rm -f "$APPLIED"
fi
if marker_is_current "$FAILED"; then
  say "a previous apply failed for $(module_version) this boot: not retrying"
  exit 0
fi
if [ -e "$FAILED" ]; then
  old=$(marker_version "$FAILED")
  say "clearing a failure marker from ${old:-an older version}: retrying for $(module_version)"
  rm -f "$FAILED"
fi

say "$ID $(module_version) on $(getprop ro.product.model) $(getprop ro.build.display.id)"

# The calibration format and the composer service were read on this exact
# model, firmware and panel. Anything else fails closed and is left untouched.
case "$(getprop ro.product.model)" in
  SM-I610*) ;;
  *) latch_failure "unsupported: not a Galaxy XR ($(getprop ro.product.model)): module disabled, nothing changed"; exit 1 ;;
esac
case "$(getprop ro.build.display.id)" in
  *I610UEU2AZF3*) ;;
  *) latch_failure "unsupported: firmware $(getprop ro.build.display.id), read on I610UEU2AZF3 only: module disabled, nothing changed"; exit 1 ;;
esac
[ "$(cat "$PANEL" 2>/dev/null)" = "SONY_e34400" ] ||
  { latch_failure "unsupported: not the Sony ECX344A panel: module disabled, nothing changed"; exit 1; }

for n in $NAMES; do
  [ -s "$EFS/$n" ] || { latch_failure "no $EFS/$n: module disabled, nothing changed"; exit 1; }
  if ! sh "$MODDIR/patch_calib.sh" "$EFS/$n" "$WORK/$n" >>"$LOG" 2>&1; then
    latch_failure "the patched copy of $n failed its checks: module disabled, nothing changed"
    exit 1
  fi
done

# Let gxr-eye60 finish its camera-provider restart first, so the two restarts
# do not cross. Abort promptly if the user disables this module meanwhile.
if [ -d /data/adb/modules/gxr-eye60 ] &&
   [ ! -e /data/adb/modules/gxr-eye60/disable ] &&
   [ ! -e /data/adb/modules/gxr-eye60/remove ]; then
  i=0
  while [ ! -e /dev/.gxr_eye60_done ] && [ "$i" -lt 90 ]; do
    [ -f "$MODDIR/disable" ] && { say "disabled while waiting for gxr-eye60: nothing done"; exit 0; }
    sleep 2
    i=$((i + 1))
  done
  say "waited $((i * 2)) s for gxr-eye60"
fi

for n in $NAMES; do
  if ! cat "$WORK/$n" >"$PERSIST/$n" || ! cmp -s "$WORK/$n" "$PERSIST/$n"; then
    say "could not write $PERSIST/$n: putting stock back"
    restore_stock || true
    latch_failure "writing the patched calibration failed: module disabled"
    exit 1
  fi
done
say "the patched calibration is in $PERSIST"

SF0=$(surfaceflinger_pid)
if ! restart_composer; then
  restore_stock || true
  latch_failure "the composer did not restart: stock restored, module disabled"
  exit 1
fi
# The composer restart takes SurfaceFlinger down with it. If the UI does not
# come back, restore stock and reload the composer once more.
if ! wait_for_ui "$SF0"; then
  restore_stock || true
  restart_composer || true
  latch_failure "the UI did not come back after the composer's restart: stock restored, module disabled"
  exit 1
fi

module_version >"$APPLIED" 2>/dev/null || true
say "done: the composer has read the patched calibration; the UI restarted once"
exit 0
