#!/system/bin/sh
# Sets the eye cameras to 60 fps once per boot and restarts the camera provider
# and perception host. The provider reads the config copy in /data. Init
# rewrites it from the untouched /vendor original on every boot (qvrd_vndr.rc).
set -eu
MODDIR=${0%/*}
[ -d "$MODDIR" ] || MODDIR=.
. "$MODDIR/common.sh"

mkdir -p "$STATE" "$WORK" 2>/dev/null || exit 1
if [ ! -e "$STATE/boot" ]; then
  : >"$LOG" 2>/dev/null || true
  : >"$STATE/boot" 2>/dev/null || true
fi
chmod 644 "$LOG" 2>/dev/null || true

# One apply at a time. apply.sh and restore.sh share this lock.
if ! take_lock; then
  say "another apply is active: nothing to do"
  exit 0
fi
# A signal must end the script, not just release the lock. Always write the
# done marker on exit so gxr-blackfloor stops waiting.
trap 'release_lock; : >"$DONE" 2>/dev/null || true' EXIT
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

say "$ID $(module_version) on $(getprop ro.product.model) $(getprop ro.build.display.id) revision $(getprop ro.revision)"

# The config lines and the services were read on this exact model and
# firmware. Anything else fails closed and is left untouched.
case "$(getprop ro.product.model)" in
  SM-I610*) ;;
  *) latch_failure "unsupported: not a Galaxy XR ($(getprop ro.product.model)): module disabled, nothing changed"; exit 1 ;;
esac
case "$(getprop ro.build.display.id)" in
  *I610UEU2AZF3*) ;;
  *) latch_failure "unsupported: firmware $(getprop ro.build.display.id), read on I610UEU2AZF3 only: module disabled, nothing changed"; exit 1 ;;
esac

if ! make_edit; then
  latch_failure "the edited config failed its checks: module disabled, nothing changed"
  exit 1
fi

if ! cat "$WORK/new.txt" >"$CFG" || ! cmp -s "$WORK/new.txt" "$CFG"; then
  say "could not write $CFG: putting stock back"
  restore_stock || true
  latch_failure "writing the config failed: module disabled"
  exit 1
fi
say "the eye cameras' six rate numbers are $RATE in $CFG"

if ! restart_cameras; then
  restore_stock || true
  restart_cameras || true
  latch_failure "the camera services did not restart: stock restored, module disabled"
  exit 1
fi

# Verify against the provider's own frame counts. The eye cameras only run
# while the headset is worn, so no report leaves the config in place, unverified.
sleep 15
R=
i=0
while [ -z "$R" ] && [ "$i" -lt 4 ]; do
  [ -f "$MODDIR/disable" ] && break
  R=$(camera_rate 20)
  i=$((i + 1))
done
if [ -z "$R" ]; then
  module_version >"$APPLIED" 2>/dev/null || true
  say "done, not verified: no eye camera report in 95 s (the headset off the head?); status reads the rate later"
elif [ "$R" -ge $((RATE - 5)) ]; then
  module_version >"$APPLIED" 2>/dev/null || true
  say "done: the eye cameras deliver $R frames a second"
else
  restore_stock || true
  restart_cameras || true
  latch_failure "the eye cameras deliver $R frames a second at the setting $RATE: stock restored, module disabled"
  exit 1
fi
exit 0
