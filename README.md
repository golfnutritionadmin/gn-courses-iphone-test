# GN Golf Bridge

GN Golf Bridge is a local-first native iPhone/iPad app for collecting golf swing and putting measurements from a Garmin Approach R10 and ExPutt RG at the same time.

## Current development scope — 0.2.0 (build 3)

- Garmin Approach R10 over Bluetooth LE through the pinned R10Kit adapter.
- ExPutt RG over local Wi-Fi using the pinned `threeputt` Rust client: manual local IP connection, TCP/ZMTP 2.0 session (port 8889), keepalive and putt events.
- Separate swing and putt records, with source, units and measurement provenance.
- Local SQLite storage for shots, putts and practice sessions; each incoming shot/putt and its session count are committed in one database transaction.
- Legacy JSON shot/session history is imported once when the SQLite database is empty; original JSON files are not deleted.
- R10 and ExPutt use independent adapters; simultaneous hardware operation is not yet validated. ExPutt connection is user-initiated and uses a manually entered local IP.
- No cloud account, remote runtime, permanent computer or gateway is required at runtime. ExPutt requires the iPad and device to share the same local Wi-Fi network; enter the device IP manually.

## Important measurement limits

- ExPutt confirms ball speed and launch direction; putter path and face angle are available when tracked.
- ExPutt field 4 is retained as raw data and marked unconfirmed, not presented as a verified putter-speed metric.
- ExPutt does not measure vertical launch or spin. These remain unavailable.
- The other eleven ExPutt result fields are preserved as raw values and are not given invented meanings.
- No synthetic live shots or fake hardware values are generated.

## Awesome Golf

The official Awesome Golf compatibility list includes Garmin Approach R10 but does not list ExPutt RG. Awesome Golf documents that the R10 can actively connect to only one device at a time. GN Golf Bridge therefore has an explicit **Release R10 for Awesome Golf** handoff; while released, GN Golf Bridge does not receive R10 swings. The official Awesome Golf Assistant supports Garmin Approach R10 and Rapsodo MLM2PRO/MLM2XPRO, not ExPutt RG. No official external-putting input API was found in the published documentation reviewed for this milestone. GN Golf Bridge does not claim to inject ExPutt putts into Awesome Golf. See the audit for source links.

## Build and validation

The XcodeGen project builds the Rust ExPutt core for iOS device and Simulator. The Rust client is linked through a small C ABI. ExPutt UDP broadcast discovery is intentionally not included: iOS requires Apple's multicast entitlement for receiving broadcast traffic, and this project does not assume entitlement approval. Enter the ExPutt's local IP address from your router's connected-device list instead. Swift Playgrounds' Package.swift path remains available for the R10-only package build when the Rust module is not linked; the ExPutt tab is intentionally not shown in that reduced package build.

The CI workflow is configured to package the combined iPhone/iPad app as a Swift Playgrounds `.swiftpm` project with a precompiled ExPutt XCFramework. Build-3 CI run #257 is still queued, so no installable artifact is available yet. After CI passes, download the workflow artifact and follow `docs/testing/IPAD-PLAYGROUNDS-INSTALL.md` to open it on the iPad without a Mac or Terminal. The source checkout alone omits the ExPutt tab until that XCFramework is present.

A first test version is not accepted until:
1. Rust protocol tests pass.
2. XcodeGen project generation and iOS Simulator build pass.
3. XCTest persistence/provenance tests pass.
4. Physical iPad + Garmin R10 and ExPutt RG tests confirm simultaneous use, real measurements, reconnect and persistence.

No physical hardware test is claimed yet. Simulator success cannot validate BLE or ExPutt Wi-Fi hardware behavior.

## Open-source components

- R10Kit: MIT, pinned revision in `Package.swift` and `project.yml`.
- threeputt: MIT option selected, upstream source version `0.3.1` pinned to Git revision `e27353cf08dbff3326b31495b56304ddbc6c2991` because the crate version was not yet available from crates.io; source is not copied into this repository.
- tenover and FlightHook: reviewed as protocol/architecture references; not linked into the iOS app. The existing iOS R10 BLE adapter remains R10Kit because tenover's documented BLE transport targets desktop operating systems, not iOS.

See `THIRD-PARTY-NOTICES.md`, `docs/architecture` and `docs/testing`.


**iOS networking constraint:** automatic UDP broadcast discovery is not included because iOS requires the Apple multicast entitlement for broadcast reception. The first test version uses manual local IP entry instead.
