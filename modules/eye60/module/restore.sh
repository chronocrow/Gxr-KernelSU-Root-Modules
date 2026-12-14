#!/system/bin/sh
# Restores the config copy from the untouched /vendor original and restarts the
# camera services, so disabling the module does not have to wait for the next boot.
set -eu
MODDIR=${0%/*}
[ -d "$MODDIR" ] || MODDIR=.
. "$MODDIR/common.sh"

mkdir -p "$STATE" 2>/dev/null || true
: >>"$LOG" 2>/dev/null || true

# Serialize with apply.sh. If an apply is in flight, wait for it to finish. The
# disable marker written by action.sh makes that apply abort at its next check.
if ! take_lock; then
  i=0
  while [ "$i" -lt 150 ]; do
    sleep 1
    i=$((i + 1))
    take_lock && break
  done
  if [ "$(cat "$LOCK/pid" 2>/dev/null || true)" != "$$" ]; then
    say "could not take the apply lock: restore not attempted"
    exit 1
  fi
fi
trap 'release_lock' EXIT
trap 'exit 1' INT TERM

# Restart the cameras only when this module owns something live. On a fresh
# install nothing is owned, so off is quick and does not disturb tracking.
need=0
[ -e "$APPLIED" ] && need=1
[ "$(cfg_state)" = stock ] || need=1
rm -f "$APPLIED" "$FAILED"

if [ "$need" = 0 ]; then
  rm -rf "$WORK"
  say "already stock: nothing to restore"
  exit 0
fi

restore_stock || { say "could not restore the stock config"; exit 1; }

if ! restart_cameras; then
  say "the stock config is on disk, but the camera services did not restart: reboot to reload it"
  exit 1
fi

rm -rf "$WORK"
say "stock config restored and the camera services reloaded it"
exit 0
