# GN Golf Simulator

The current Render website is a visual prototype, not the hardware runtime. The native iOS proof of concept is being developed on branch `foundation/r10-native-poc`.

## Current scope
- Native iOS shell with R10Kit BLE adapter.
- Real R10 shot events, connection state, device info and battery stream.
- Shot fields remain unavailable when the device does not report them.
- No fabricated carry, total distance, or demo shots in live mode.

## Important
R10Kit is unofficial and reverse-engineered. It targets iOS 17+. This source has not yet been built with the iOS SDK or tested on a physical iPhone/R10. A successful repository commit is not a successful app build. First package resolution needs internet; runtime capture is intended to be local.

See `docs/architecture` and `docs/testing`.
