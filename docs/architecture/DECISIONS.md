# Architecture decisions

1. Native iOS owns Bluetooth. Safari is not the hardware runtime.
2. Each device has its own adapter; all adapters emit a canonical GN shot model.
3. Every value records provenance: measured, derived, estimated, or unavailable.
4. Missing values stay missing. A practice swing without ball data is not a ball flight.
5. Physics computes trajectories from initial conditions and explicit environmental assumptions; animation only renders results.
6. Player data, sessions, shots, settings and course metadata are local-first.
7. Existing web prototype remains intact until native screens replace it.

8. GN Golf Bridge is a standalone native iOS project. Device adapters are independent and may run concurrently.
14. ExPutt uses manual local IP over TCP on iOS. UDP broadcast discovery is not enabled because Apple requires the multicast entitlement for broadcast receive; this project does not assume entitlement approval.
9. R10 and ExPutt events are persisted locally in SQLite. A device event and its associated session-counter update are committed atomically.
10. ExPutt protocol interoperability uses the upstream threeputt crate through a narrow C ABI; the crate is pinned to 0.3.1 and its MIT license is retained.
11. The ExPutt result's 16 raw values are retained. Only fields confirmed by the upstream device documentation are exposed as measured; field 4 remains unconfirmed and unknown fields remain raw.
12. Awesome Golf integration is not implemented unless an official external-putting interface is documented and verified. Official compatibility of the R10 does not imply support for injecting ExPutt putts. Awesome Golf documents one active R10 connection at a time; GN Golf Bridge provides an explicit release/resume handoff and does not claim simultaneous R10 BLE access.
13. A reduced Swift Playgrounds package build may omit the Rust ExPutt module; only the XcodeGen build with the linked Rust library is the combined R10 + ExPutt test target.
