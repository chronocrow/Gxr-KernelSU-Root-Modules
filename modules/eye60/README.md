# Galaxy XR eye tracking at 60 Hz

Strict GXR KernelSU module for the Samsung Galaxy XR (SM-I610). It runs the eye
cameras and eye tracker at 60 frames a second instead of 30, lowering gaze
latency for foveated streaming and rendering. 60 is the sensors' ceiling.
Exposure, gain and LEDs are not changed.

**Warning:** the module restarts the camera provider and perception host once.
Every camera stops for some seconds and the headset reports that it cannot track
its surroundings. This is normal.

## Requirements

- Galaxy XR (SM-I610), firmware `I610UEU2AZF3`.
  Other models or firmware fail closed before anything is written.
- KernelSU GXR.
- The package installs disabled. Enabling is a separate action.

## Install

Install through Sources or the release ZIP. The repository README covers the
generic steps. Enable the module, use the Manager's soft restart, then check the
Action button. The config should read `edited`, the provider and perception host
should be running, and the reported rate should be near 60 while the headset is
worn.

The eye cameras only run while the headset is on the head, so a status taken
off-head can report no frame count even when the setting is active.

## Action

The Action button reports state only. It never toggles anything:

- whether `/data/vendor/qvr/anorak_camera.txt` is `stock`, `edited` or `unknown`
- the eye-camera rate lines from that file
- camera provider and perception host state
- the live rate and whether this boot applied the edit
- the recent log when an apply failed

`action.sh on` enables and applies the edit now.
`action.sh off` restores the untouched `/vendor` config, restarts the camera
services and prints `GXR_UPDATE_STATE=STOCK` only after verification.
`action.sh status` is read-only.

## Lifetime and restore

- The `/vendor` original is never modified.
- The module edits six rate values in `/data/vendor/qvr/anorak_camera.txt`.
  Init rewrites that copy from `/vendor` on every boot.
- Disable the module and reboot, run `action.sh off`, or uninstall it. All three
  return the config to stock.
- State and logs live under `/dev/gxr-eye60` and
  `/data/local/tmp/gxr-eye60.log`.
