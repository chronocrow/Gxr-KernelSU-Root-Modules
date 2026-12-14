#!/system/bin/sh
# Shared paths and helpers for gxr-eye60. Sourced by the other scripts, never
# executed directly. The caller sets MODDIR before sourcing this file.

ID=gxr-eye60
RATE=60
# Paths are overridable so the package can be exercised in a host sandbox.
# On device the defaults below are the only values used.
CFG=${CFG:-/data/vendor/qvr/anorak_camera.txt}
QVRDIR=${QVRDIR:-/vendor/etc/qvr}
WORK=${WORK:-/data/local/tmp/$ID}
LOG=${LOG:-/data/local/tmp/$ID.log}
STATE=${STATE:-/dev/$ID}
# gxr-blackfloor waits for this marker before it restarts the composer.
DONE=${DONE:-/dev/.gxr_eye60_done}
APPLIED=$STATE/applied
FAILED=$STATE/failed
LOCK=$STATE/apply.lock
PROVIDER=${PROVIDER:-vendor.camera-provider-2-7}
PROVIDER_PROC=${PROVIDER_PROC:-vendor.qti.camera.provider@2.7-service_64}
PHOST=${PHOST:-vendor.perceptionhost}
PHOST_PROC=${PHOST_PROC:-android.hardware.perceptionhost}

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

stock_src() {
  # The /vendor file init copies to $CFG on boot: per hardware revision if
  # present, else the generic one.
  s="$QVRDIR/anorak_camera_hwid_r$(getprop ro.revision 2>/dev/null).txt"
  [ -f "$s" ] || s="$QVRDIR/anorak_camera.txt"
  echo "$s"
}

cfg_state() {
  # Prints stock, edited or unknown.
  if cmp -s "$(stock_src)" "$CFG" 2>/dev/null; then
    echo stock
  elif [ -f "$WORK/new.txt" ] && cmp -s "$WORK/new.txt" "$CFG" 2>/dev/null; then
    echo edited
  else
    echo unknown
  fi
}

make_edit() {
  # Writes $WORK/new.txt: the stock config with the six eye-camera rate values
  # set to $RATE. Fails unless those six lines changed. Exposure, gain and LED
  # lines are never touched.
  src=$(stock_src)
  [ -s "$src" ] || { say "no stock config at $src"; return 1; }
  mkdir -p "$WORK" 2>/dev/null || return 1
  sed -E -e "s/^(eye-tracking-(left|right)_camera_(res|quarter_res) *= *1280 640) 30 30 *\$/\\1 $RATE $RATE/" \
         -e "s/^(eye-tracking-(left|right)_camera_additional_cam_stream *= *native_downsample 640 640) 30 /\\1 $RATE /" \
         "$src" >"$WORK/new.txt" || return 1
  c=$(grep -c -E "^eye-tracking-(left|right)_camera_(res|quarter_res) *= *1280 640 $RATE $RATE\$|^eye-tracking-(left|right)_camera_additional_cam_stream *= *native_downsample 640 640 $RATE " "$WORK/new.txt" || true)
  # toybox diff prints unified output (+), busybox and GNU the classic form (>).
  d=$(diff "$src" "$WORK/new.txt" 2>/dev/null | grep -c -E '^(> |[+][^+])' || true)
  [ "$(wc -l <"$src")" = "$(wc -l <"$WORK/new.txt")" ] || d=lines
  if [ "$c" != 6 ] || [ "$d" != 6 ]; then
    say "the stock config is not the one this module knows (changed: $d, matching: $c; 6 and 6 expected)"
    rm -f "$WORK/new.txt"
    return 1
  fi
  return 0
}

restore_stock() {
  src=$(stock_src)
  [ -s "$src" ] || { say "no stock config at $src: cannot restore"; return 1; }
  cat "$src" >"$CFG" || { say "could not write $CFG"; return 1; }
  cmp -s "$src" "$CFG" || { say "$CFG does not match $src after restore"; return 1; }
  return 0
}

restart_one() {
  # $1 is the init service, $2 its process name. Restart it and wait for a
  # new, live process. Falls back to kill -9 so init respawns it if
  # ctl.restart did not take.
  P0=$(pidof "$2" 2>/dev/null || true)
  setprop ctl.restart "$1" 2>/dev/null || true
  i=0
  P1=
  while [ "$i" -lt 20 ]; do
    sleep 1
    i=$((i + 1))
    P1=$(pidof "$2" 2>/dev/null || true)
    [ -n "$P1" ] && [ "$P1" != "$P0" ] && break
  done
  if [ -z "$P1" ] || [ "$P1" = "$P0" ]; then
    say "init did not restart $1 (pid ${P0:-none}): killing it"
    [ -n "$P0" ] && kill -9 "$P0" 2>/dev/null || true
    i=0
    P1=
    while [ "$i" -lt 20 ]; do
      sleep 1
      i=$((i + 1))
      P1=$(pidof "$2" 2>/dev/null || true)
      [ -n "$P1" ] && [ "$P1" != "$P0" ] && break
    done
  fi
  if [ -n "$P1" ] && [ "$P1" != "$P0" ] &&
     [ "$(getprop "init.svc.$1" 2>/dev/null)" = "running" ]; then
    say "$1 restarted (pid ${P0:-none} -> $P1)"
    return 0
  fi
  say "$1 did not come back (pid ${P0:-none} -> ${P1:-none})"
  return 1
}

restart_cameras() {
  # The QVR cameras run inside the camera provider, which reads the config
  # when it starts. The perception host is its client and restarts second.
  restart_one "$PROVIDER" "$PROVIDER_PROC" || return 1
  restart_one "$PHOST" "$PHOST_PROC" || return 1
  return 0
}

camera_rate() {
  # $1 is the sampling time in seconds. Prints the eye cameras' fps from the
  # camera provider's log, or nothing if there was no report (headset not worn).
  since=$(date '+%m-%d %H:%M:%S.000')
  sleep "$1"
  logcat -d -v threadtime -T "$since" 2>/dev/null |
    grep -o -E "camera eye-tracking-(left|right) succeeds, acquired [0-9]+ frames in time [0-9.]+s" |
    awk '{ f += $5; t += $9 } END { if (t > 0) printf "%.0f", f / t }'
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

latch_failure() {
  # Fail closed: no same-boot retry and no next-boot loop. The marker records
  # the version so installing a replacement can retry instead of inheriting an
  # old failure from the same boot.
  say "$*"
  module_version >"$FAILED" 2>/dev/null || true
  : >"$MODDIR/disable" 2>/dev/null || true
}
