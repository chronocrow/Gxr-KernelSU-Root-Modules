# Gxr-KernelSU-Root-Modules

## Black floor fix
- Turns off samsung's broken dither implementation which raises blacks to around 4% of max brightness. Achieves true blacks
- Warning: This restarts the display composer, so the headset will go black for a few seconds.
- Safety: Cleared on boot. No permanent system files are overwritten

## Eye tracking rate up
- Polls the ET broker at 60hz instead of 30hz, leading to lower gaze latency for foveated streaming or rendering.
- Warning: This restarts perception host, and the camera broker, so the headset will lose tracking for a few seconds with a message saying it cannot track it's surroundings. This is normal
- Safety: Cleared on boot. No permanent system files are overwritten
