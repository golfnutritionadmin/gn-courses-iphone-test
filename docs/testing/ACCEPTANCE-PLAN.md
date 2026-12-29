# GN Golf Bridge acceptance plan

## 0. First device-bridge test version — mandatory gates

### Build and installation
- [ ] Rust unit tests pass for the pinned threeputt dependency wrapper.
- [ ] XcodeGen project generation succeeds.
- [ ] iOS Simulator build succeeds for iPhone and iPad target families.
- [ ] XCTest passes for JSON migration, SQLite persistence, retention, provenance and session transactions.
- [ ] Install and launch on the user's iPad Pro (M1, iPadOS version recorded).
- [ ] Bluetooth and Local Network permissions appear with accurate explanations.
- [ ] App launches and displays local-storage errors rather than silently accepting measurements if SQLite cannot open.

### Garmin Approach R10
- [ ] Bluetooth permission and powered-off states are handled.
- [ ] R10 discovery, connect, handshake and disconnect work.
- [ ] Battery/model/firmware displayed only if supplied.
- [ ] One real ball strike creates exactly one record.
- [ ] Practice/no-ball event is classified separately where the R10 reports it.
- [ ] Missing values remain unavailable; spin provenance is retained.
- [ ] Reconnect after range loss and app background/foreground works.
- [ ] A device shot counter restarting after reconnect does not reject new shots.

### ExPutt RG
- [ ] ExPutt RG is in Mobile Mode and connected to the same local Wi-Fi network as the iPad.
- [ ] Find the ExPutt RG local IP in the router's connected-device list.
- [ ] Manual IP connection works over TCP port 8889.
- [ ] Local Network permission prompt is shown and can be allowed in the foreground.
- [ ] Confirm the app works without the multicast entitlement; no UDP broadcast discovery is attempted.
- [ ] TCP/ZMTP 2.0 handshake on port 8889 completes.
- [ ] Mat search completes and device reports ready.
- [ ] One real putt creates exactly one putt record.
- [ ] Ball speed and launch direction match the ExPutt display for the same putt.
- [ ] Putter path and face angle are shown only when tracked.
- [ ] Putter-speed field 4 remains explicitly unconfirmed.
- [ ] All 16 raw fields are retained; unknown fields are not relabeled.
- [ ] Vertical launch and spin remain unavailable.
- [ ] Disconnect, power loss, Wi-Fi loss and bounded reconnect are tested.

### Simultaneous operation and local storage
- [ ] R10 and ExPutt are connected simultaneously on the same iPad.
- [ ] R10 swings are never classified as putts; ExPutt putts are never classified as full swings.
- [ ] Both event streams remain responsive while the other device sends events.
- [ ] Both device types can be associated with the same active practice session.
- [ ] Session count increments once per persisted swing or putt.
- [ ] Simultaneous events do not lose, duplicate or cross-associate records.
- [ ] Force-quit/relaunch preserves all saved shots, putts and sessions.
- [ ] SQLite database and WAL files remain protected by iOS file protection.
- [ ] The last 500 swings and last 500 putts remain available independently.

### Diagnostics and settings
- [ ] R10 battery/model/firmware and ExPutt connection status, last protocol event and errors are visible.
- [ ] ExPutt IP address persists after restart.
- [ ] Left/right handedness setting persists and starts a new ExPutt session correctly.
- [ ] No device identifiers, serials, IP addresses or raw telemetry are sent to cloud services.

### Awesome Golf
- [ ] Verify the R10 release/resume handoff: release from GN Golf Bridge, connect R10 directly to Awesome Golf, then return and resume GN Golf Bridge.
- [ ] Do not attempt simultaneous R10 BLE connections; Awesome Golf documents only one active connection at a time.
- [ ] Do not claim ExPutt putt forwarding unless Awesome Golf documents and verifies an official external-putting interface.
- [ ] No reverse-engineered Awesome Golf integration, protocol bypass or synthetic putt injection.

## 1. Later simulator features — separate acceptance gates

### Physics and shot tracer
- [ ] Trajectory uses measured launch conditions and declared assumptions.
- [ ] Wind, gravity, drag and spin parameters documented.
- [ ] Calibration dataset versioned.
- [ ] Carry, apex, landing, bounce and roll compared with reference data.
- [ ] Error bands reported; no false precision.

### Range, putting and course play
- [ ] Driving Range tested independently from device capture.
- [ ] Putting uses a separate roll/slope/hole-capture model.
- [ ] Course play, scorecard, player profiles and settings tested independently.
- [ ] No course is presented as playable unless course geometry and scoring are implemented.

## Release gate
- [ ] Each release has a restore point and rollback instructions.
- [ ] Version/changelog and device/firmware/iOS test record updated.
- [ ] Automated build and tests pass.
- [ ] Physical iPad + R10 + ExPutt acceptance completed before calling the combined bridge release-ready.
