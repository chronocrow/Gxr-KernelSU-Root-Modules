#!/system/bin/sh
# KernelSU late_start service stage. Stay trivial: hand off to auto.sh and
# return immediately so boot is never blocked.
MODDIR=${0%/*}
[ -d "$MODDIR" ] || MODDIR=.
[ -f "$MODDIR/module.prop" ] || exit 0
[ -f "$MODDIR/disable" ] && exit 0
[ -f "$MODDIR/remove" ] && exit 0
exec sh "$MODDIR/auto.sh" resume
