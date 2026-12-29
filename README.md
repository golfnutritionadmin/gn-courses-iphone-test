# GN Golf Simulator

The current Render website is a visual prototype, not the hardware runtime. The native iOS proof of concept is being developed on branch `foundation/r10-native-poc`.

## Current scope
- Create and close local golf practice sessions; associate new R10 shots with the active session.
- Reconcile session shot counts from saved shots after app restart.
- Native iOS shell with R10Kit BLE adapter.
- R10 connection state, shot events, device info and battery stream.
- Local JSON shot history with metric provenance.
- Shot fields remain unavailable when the device does not report them.
- No fabricated carry, total distance, or demo shots in live mode.

## Validation status
- GitHub Actions successfully built the iOS Simulator app in run #3.
- Version 0.1.2/0.1.3 adds XCTest coverage for shot history, metric validation and session persistence; the corrected CI test run is pending.
- No physical iPhone/iPad + Garmin Approach R10 test has been performed.
- Bluetooth behavior cannot be validated by the Simulator build.

## Important
R10Kit is unofficial and reverse-engineered, targets iOS 17+, and is pinned to a fixed revision. First package resolution needs internet; runtime capture is intended to be local. Preserve its MIT license notice when redistributing; see `THIRD-PARTY-NOTICES.md`.

See `docs/architecture` and `docs/testing`.
