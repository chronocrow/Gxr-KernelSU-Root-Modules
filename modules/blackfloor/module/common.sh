#!/system/bin/sh
# Shared paths and helpers for gxr-blackfloor. Sourced by the other scripts,
# never executed directly. The caller sets MODDIR before sourcing this file.

ID=gxr-blackfloor
# Paths are overridable so the package can be exercised in a host sandbox.
# On device the defaults below are the only values used.
EFS=${EFS:-/mnt/vendor/efs/display}
PERSIST=${PERSIST:-/mnt/vendor/persist/display}
WORK=${WORK:-/data/local/tmp/$ID}
LOG=${LOG:-/data/local/tmp/$ID.log}
STATE=${STATE:-/dev/$ID}
PANEL=${PANEL:-/sys/class/lcd/panel/lcd_type}
APPLIED=$STATE/applied
FAILED=$STATE/failed
LOCK=$STATE/apply.lock
NAMES="factory_calib_data_XR2_SONY_ECX344A.json factory_calib_data_XR2_SONY_ECX344A_SUB.json"
COMPOSER=${COMPOSER:-vendor.qti.hardware.display.composer}
COMPOSER_PROC=${COMPOSER_PROC:-vendor.qti.hardware.display.composer-service}

module_version() {
  sed -n 's/^version=//p' "$MODDIR/module.prop" 2>/dev/null | head -n 1
}

marker_version() { cat "$1" 2>/dev/null || true; }

marker_is_current() {
  [ -e "$1" ] || return 1
  v=$(marker_version "$1")
  [ -n "$v" ] && [ "$v" = "$(module_version)" ]
}

say() { echo "$(date '+%m-%d %H:%M:%S') $*" >>"$LOG" 2>/dev/null || true; }

composer_pid() { pidof "$COMPOSER_PROC" 2>/dev/null || true; }

file_state() {
  # $1 is a calibration file name. Prints stock, patched or unknown.
  if cmp -s "$EFS/$1" "$PERSIST/$1" 2>/dev/null; then
    echo stock
  elif [ -f "$WORK/$1" ] && cmp -s "$WORK/$1" "$PERSIST/$1" 2>/dev/null; then
    echo patched
  else
    echo unknown
  fi
}

restore_stock() {
  # Copy the untouched EFS originals over persist and verify. Does not restart
  # the composer. The caller decides whether a live reload is needed.
  for n in $NAMES; do
    [ -s "$EFS/$n" ] || { say "no $EFS/$n: cannot restore"; return 1; }
    cat "$EFS/$n" >"$PERSIST/$n" || { say "could not write $PERSIST/$n"; return 1; }
    cmp -s "$EFS/$n" "$PERSIST/$n" ||
      { say "$PERSIST/$n does not match EFS after restore"; return 1; }
  done
  return 0
}

restart_composer() {
  # Restart the composer and wait for a new, live process. Falls back to
  # kill -9 so init respawns it if ctl.restart did not take.
  P0=$(composer_pid)
  setprop ctl.restart "$COMPOSER" 2>/dev/null || true
  i=0
  P1=
  while [ "$i" -lt 20 ]; do
    sleep 1
    i=$((i + 1))
    P1=$(composer_pid)
    [ -n "$P1" ] && [ "$P1" != "$P0" ] && break
  done
  if [ -z "$P1" ] || [ "$P1" = "$P0" ]; then
    say "init did not restart the composer (pid ${P0:-none}): killing it"
    [ -n "$P0" ] && kill -9 "$P0" 2>/dev/null || true
    i=0
    P1=
    while [ "$i" -lt 20 ]; do
      sleep 1
      i=$((i + 1))
      P1=$(composer_pid)
      [ -n "$P1" ] && [ "$P1" != "$P0" ] && break
    done
  fi
  if [ -n "$P1" ] && [ "$P1" != "$P0" ] &&
     [ "$(getprop init.svc.$COMPOSER 2>/dev/null)" = "running" ]; then
    say "the display composer restarted (pid ${P0:-none} -> $P1)"
    return 0
  fi
  say "the display composer did not come back (pid ${P0:-none} -> ${P1:-none})"
  return 1
}

take_lock() {
  # mkdir is the lock and holds the owner's pid. A lock whose owner has died
  # is taken over, so a killed apply cannot block restore for the whole boot.
  if mkdir "$LOCK" 2>/dev/null; then
    echo $$ >"$LOCK/pid" 2>/dev/null || true
    return 0
  fi
  owner=$(cat "$LOCK/pid" 2>/dev/null || true)
  if [ -z "$owner" ] || [ ! -d "/proc/$owner" ]; then
    say "taking over a lock left by pid ${owner:-unknown}, which is gone"
    rm -rf "$LOCK"
    if mkdir "$LOCK" 2>/dev/null; then
      echo $$ >"$LOCK/pid" 2>/dev/null || true
      return 0
    fi
  fi
  return 1
}

release_lock() {
  # Only the owner releases the lock.
  [ "$(cat "$LOCK/pid" 2>/dev/null || true)" = "$$" ] || return 0
  rm -rf "$LOCK"
}

surfaceflinger_pid() { pidof surfaceflinger 2>/dev/null || true; }

wait_for_ui() {
  # $1 is the SurfaceFlinger pid before the restart (for the log). Waits up
  # to 90 s for SurfaceFlinger to be running with a pid stable for 5 s.
  i=0
  last=
  held=0
  while [ "$i" -lt 90 ]; do
    sleep 1
    i=$((i + 1))
    p=$(surfaceflinger_pid)
    if [ -n "$p" ] && [ "$p" = "$last" ] &&
       [ "$(getprop init.svc.surfaceflinger 2>/dev/null)" = "running" ]; then
      held=$((held + 1))
      if [ "$held" -ge 5 ]; then
        say "SurfaceFlinger is up (pid ${1:-none} -> $p) after ${i} s"
        return 0
      fi
    else
      held=0
    fi
    last=$p
  done
  say "SurfaceFlinger did not settle within ${i} s (pid ${1:-none} -> ${last:-none})"
  return 1
}

latch_failure() {
  # Fail closed: no same-boot retry and no next-boot loop. The marker records
  # the version so installing a replacement can retry instead of inheriting an
  # old failure from the same boot.
  say "$*"
  module_version >"$FAILED" 2>/dev/null || true
  : >"$MODDIR/disable" 2>/dev/null || true
}
