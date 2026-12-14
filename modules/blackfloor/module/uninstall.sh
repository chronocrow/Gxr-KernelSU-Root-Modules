#!/system/bin/sh
# Runs when the module is removed. Put the EFS originals back immediately so the
# next composer start reads stock calibration even before the next boot.
# This script must not depend on Android framework services.
EFS=/mnt/vendor/efs/display
PERSIST=/mnt/vendor/persist/display
for n in factory_calib_data_XR2_SONY_ECX344A.json factory_calib_data_XR2_SONY_ECX344A_SUB.json; do
  [ -s "$EFS/$n" ] && cat "$EFS/$n" >"$PERSIST/$n"
done

rm -rf /data/local/tmp/gxr-blackfloor /data/local/tmp/gxr-blackfloor.log
rm -rf /dev/gxr-blackfloor

# Backstop: android.hardware.perceptionhost.rc copies EFS -> persist on boot,
# so a missing or failed uninstall can never leave the patched file permanent.
exit 0
