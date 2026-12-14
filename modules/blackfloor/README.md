# Galaxy XR black floor

Strict GXR KernelSU module for the Samsung Galaxy XR (SM-I610). It turns off
Samsung's QDCM PostBlendIGC dithering, which raises blacks to around 4% of max
brightness. With the dithering off, blacks are true black.

**Warning:** the module restarts the display composer once. The headset display
goes black for a few seconds while it comes back.

## Requirements

- Galaxy XR (SM-I610), firmware `I610UEU2AZF3`, panel `SONY_e34400`.
  Other models, firmware or panels fail closed before anything is written.
- KernelSU GXR.
- The package installs disabled. Enabling is a separate action.

## Install

Install through Sources or the release ZIP. The repository README covers the
generic steps. Enable the module, use the Manager's soft restart, then check the
Action button. The calibration should read `patched` and the composer should be
running.

## Action

The Action button reports state only. It never toggles anything:

- calibration state of the main and SUB files (`stock`, `patched` or `unknown`)
- composer process and whether this boot applied the patch
- the recent log when an apply failed

`action.sh on` enables and applies the patch now.
`action.sh off` restores the untouched EFS calibration, restarts the composer
and prints `GXR_UPDATE_STATE=STOCK` only after verification.
`action.sh status` is read-only.

## Lifetime and restore

- The EFS originals are never modified.
- The patched copies live in `/mnt/vendor/persist/display`. Init rewrites them
  from EFS on every boot.
- Disable the module and reboot, run `action.sh off`, or uninstall it. All three
  return the display to stock.
- State and logs live under `/dev/gxr-blackfloor` and
  `/data/local/tmp/gxr-blackfloor.log`.
