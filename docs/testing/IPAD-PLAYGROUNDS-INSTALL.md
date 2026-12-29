# GN Golf Bridge — iPad test package

This package is assembled by GitHub Actions after the Rust tests, XcodeGen build and iOS Simulator XCTest pass. It contains the precompiled ExPutt Rust XCFramework, so no Mac or Terminal is needed to build the package on the iPad. ExPutt connects by manually entered local IP. UDP broadcast discovery is not included because iOS requires Apple's multicast entitlement for receiving broadcast traffic, and this project does not assume that entitlement.

## Open on iPad

1. Open the successful GitHub Actions run linked from the project Pull Request.
2. Under **Artifacts**, download `GN-Golf-Bridge-0.2.0-build3-Playgrounds`.
3. Open the downloaded ZIP in the iPad Files app; iPadOS extracts it into a folder.
4. Open the extracted `GN-Golf-Bridge-0.2.0-build3.swiftpm` package folder in Swift Playgrounds. If the share sheet appears, choose **Open in Swift Playgrounds**.
5. Allow Swift Playgrounds to resolve the R10Kit package dependency. The first package resolution requires internet; the app's device communication and saved data run locally.
6. Run GN Golf Bridge on the iPad and grant Bluetooth and Local Network access when iPadOS asks.

## First physical test

1. Power on the Garmin Approach R10 and keep it nearby.
2. Connect the iPad to the same Wi-Fi network as the ExPutt RG.
3. Put the ExPutt RG into Mobile Mode.
4. In GN Golf Bridge, check the Garmin R10 tab for the Bluetooth connection and READY status.
5. Open your router's connected-device list and find the ExPutt RG's local IP address. The displayed device name can vary by router.
6. In GN Golf Bridge, open ExPutt RG, enter that IP address and tap **Verbind met IP-adres**.
7. Allow Local Network access when iPadOS asks. If access was previously denied, enable it under **Instellingen → Privacy en beveiliging → Lokaal netwerk** and retry.
8. Wait for the ExPutt status to become **Verbonden — meetklaar**.
9. Start a training session. Make one R10 shot and one ExPutt putt.
10. Check that the swing appears in R10 history and the putt appears in ExPutt history. Both should increment the same session count.
11. Force-quit and reopen the app. Confirm that the records and session remain.

## Report issues

Record the iPad model and iPadOS version, R10 firmware, ExPutt firmware (if available in its own app/device menu), the ExPutt IP address, last displayed device status and the exact action that failed. Do not report a measurement as wrong without noting the same shot/putt's device-displayed value.

## Important limits

- This package is a first device-bridge test, not a finished golf simulator.
- No physical device compatibility is claimed until the above test is completed.
- The iOS Simulator cannot validate Bluetooth hardware or iOS Local Network permission behavior. Apple explicitly requires Local Network behavior to be tested on a real device.
- Awesome Golf receives no ExPutt putt injection; the published external integration route has not been verified.
