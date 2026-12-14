#!/system/bin/sh
# Runs when the module is removed. Put the /vendor original back so the next
# camera provider start reads the stock config even before the next boot.
# This script must not depend on Android framework services.
S="/vendor/etc/qvr/anorak_camera_hwid_r$(getprop ro.revision).txt"
[ -f "$S" ] || S=/vendor/etc/qvr/anorak_camera.txt
[ -s "$S" ] && cat "$S" >/data/vendor/qvr/anorak_camera.txt

rm -rf /data/local/tmp/gxr-eye60 /data/local/tmp/gxr-eye60.log
rm -rf /dev/gxr-eye60 /dev/.gxr_eye60_done

# Backstop: qvrd_vndr.rc copies /vendor -> /data at every boot, so a missing or
# failed uninstall can never leave the edited file permanent.
exit 0
