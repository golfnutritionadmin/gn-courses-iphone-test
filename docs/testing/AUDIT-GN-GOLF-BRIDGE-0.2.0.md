# GN Golf Bridge — technical audit, first integration slice
Date: 29 December 2026

## Project and repository state
- Standalone development branch: `bridge/first-test-version`.
- Restore point before SQLite/ExPutt work: `checkpoint/pre-bridge-sqlite-2026-12-29`.
- Base remains `foundation/r10-native-poc`; `main` is not modified.
- App identity: GN Golf Bridge 0.2.0 (build 3).
- The earlier GN Courses foundation is retained as the base; the first combined bridge implementation is isolated on this branch.

## Implemented in source (not yet accepted as a working hardware release)
1. **Local SQLite**
   - `GNGolfBridge-v1.sqlite` stores R10 shots, ExPutt putts and practice sessions.
   - Shot/putt insert and corresponding session-count update run in one SQLite transaction.
   - Latest 500 swing records and latest 500 putts are retained independently.
   - Previous JSON shot/session files are imported only when the corresponding SQLite tables are empty; source JSON files are not deleted.
   - Database uses WAL, FULL synchronous writes, busy timeout, schema version 1 and iOS file protection on the Documents directory and main database file.
2. **ExPutt RG protocol adapter**
   - Rust FFI wrapper consumes upstream `threeputt` 0.3.1 source pinned to commit `e27353cf08dbff3326b31495b56304ddbc6c2991`; the 0.3.1 crate was not yet published on crates.io at the time of the first CI run.
   - The iOS app uses a manually entered local IP and TCP port 8889 with the upstream ZMTP 2.0 session implementation. Apple TN3179 requires the multicast entitlement for receiving UDP broadcast on iOS; this app does not request it. The first test build therefore uses manual IP and TCP unicast only.
   - Rust client manages handshake, mat search, keepalive and putt events.
   - Swift screen provides manual IP entry, handedness, readiness-gated mat re-detection, connection status and last-event/unknown-packet diagnostics.
   - Disconnect sends the protocol goodbye, half-closes TCP and drains final device bytes before releasing the session.
   - Connection retries are bounded (2, 4, 8, 15, 15 seconds).
3. **Canonical putt record**
   - Stores measured ball speed and launch direction.
   - Stores putter path and face angle when supplied.
   - Stores all 16 raw fields. The protocol provides no putt timestamp, so `PuttRecord.receivedAt` is the app's local receipt time, not an asserted impact time.
   - Field 4 is explicitly marked unconfirmed; unknown values are not given fabricated meanings.
   - Vertical launch and spin are unavailable, not zero.
4. **Combined sessions**
   - ExPutt putts are linked to the active local training session and increment the same session activity count as R10 swings.
   - R10 and ExPutt adapters are independent objects and can be active at the same time in the app architecture; concurrent hardware operation remains untested.

## Open-source reuse and licensing
- **R10Kit** remains the iOS BLE dependency, pinned to revision `c89c89b1d8fc55129bc56f7dd0c6809dc1f1ec33`, MIT.
- **threeputt 0.3.1** is consumed from the pinned upstream Git revision `e27353cf08dbff3326b31495b56304ddbc6c2991`, MIT option selected. Its source is not copied into this repository; license text is retained under `rust/gn_exputt/licenses`.
- **tenover** was reviewed as a Garmin R10 protocol reference. It is not linked into the app; the current iOS BLE transport remains R10Kit.
- **FlightHook** was reviewed as a bridge/adapter architecture reference. No FlightHook source is copied or linked.
- threeputt describes itself as beta and says its ExPutt protocol was verified against one ExPutt RG on firmware 1.21.2176. This is not proof against the user's unit/firmware.

## Awesome Golf decision
Official documentation currently lists Garmin Approach R10 as compatible, but does not list ExPutt RG among compatible launch monitors. The official Awesome Golf Assistant documentation lists Garmin Approach R10 and Rapsodo MLM2PRO/MLM2XPRO, not ExPutt RG. No official external-putting injection API was found in the reviewed public documentation. Therefore:
- Direct R10 use with Awesome Golf is supported, but not simultaneously with GN Golf Bridge's R10 BLE connection.
- GN Golf Bridge includes an explicit R10 release/resume handoff. While released, it does not collect R10 swings.
- ExPutt putts are not forwarded into Awesome Golf. ExPutt background operation while Awesome Golf is foreground is not validated.
- No unsupported protocol, simulated integration or bypass is implemented.
Sources:
- https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy
- https://www.awesome-golf.com/en/docs/reference/launch-monitors/compatibility
- https://www.awesome-golf.com/en/docs/reference/apps/assistant
- https://www.awesome-golf.com/en/launch-monitors
- https://www.awesome-golf.com/en/docs/guides/how-to-connect-garmin-approach-r10

## Test evidence and limitations
| Area | Source/code review | Automated result | Physical device |
|---|---|---|---|
| R10 BLE | Existing pinned R10Kit integration reviewed | Prior older revision compiled in CI run #3; current branch not yet built | Not run |
| R10 shot mapping | Existing event mapping reviewed | Build-3 CI run #257 is queued; no successful result yet | Not run |
| SQLite shots/sessions | Schema and transactions reviewed; XCTest added | Pending | Not run |
| SQLite putts/session counts | Transaction and raw-data persistence tests added | Pending | Not run |
| ExPutt UDP discovery | Not enabled; iOS multicast entitlement is not assumed | Not applicable | Not run |
| ExPutt TCP/ZMTP | Uses upstream Client implementation through FFI | Rust tests/build pending; build-3 CI run #257 is queued | Not run |
| Simultaneous R10 + ExPutt | Separate adapters and event persistence wired | No concurrency test result yet | Not run |
| Reconnect | Bounded Swift reconnect loop in source | No network simulation test yet | Not run |
| Awesome Golf external putting | No official interface found in reviewed public docs | Not applicable | Not run |
| iPhone/iPad layout | SwiftUI screens target iOS 17 and device families 1,2 | Build pending | Not run |
| Background lifecycle, memory, BLE stability | Not yet measured | Not run | Not run |
| App Store / TestFlight readiness | Not established; signing, privacy review, lifecycle and packaging remain | Not run | Not run |

## Known release blockers
1. The iOS Simulator cannot prove CoreBluetooth or ExPutt local-network behavior.
2. No physical iPad + Garmin Approach R10 + ExPutt RG test has been performed.
3. Rust toolchain, iOS static-library link and C module import must pass CI before the combined XcodeGen build can be called compilable.
4. The repository Package.swift conditionally includes the ExPutt binary target when `GNExPutt.xcframework` is present. CI is configured to build an iOS device + simulator XCFramework and package a `.swiftpm` app for direct iPad opening; this artifact path has not yet been validated because build-3 run #257 is queued. The raw source checkout without the artifact omits the ExPutt tab.
5. The app does not yet include a golf physics engine, shot tracer, Driving Range game, putting simulation, playable course engine, player profiles or a production Awesome Golf bridge. The current milestone is device capture and local data collection, not the complete simulator.
6. No physical performance, memory, reconnect or background test is claimed.

## Release decision
**Not yet a first test release.** This is an implementation slice awaiting Rust compilation, XcodeGen build, XCTest and hardware validation. Keep the branch and pull request isolated; do not merge to `main` or label it hardware-verified until all applicable gates pass.
