# Changelog

## 0.2.0 (build 3)
- Correctly pin the ExPutt Rust client to upstream Git revision e27353cf08dbff3326b31495b56304ddbc6c2991 because the 0.3.1 source had not been published to crates.io.
- Add the missing 1024×1024 GN Golf Bridge app icon.
- Correct simulator/device Rust library search paths and coalesce redundant CI runs.
- Keep ExPutt networking manual-IP only on iOS; do not rely on multicast entitlement.
- Correct the iOS Local Network permission usage-description key.
- Harden optional raw telemetry and unknown-packet decoding.


## 0.2.0 (build 2) — iOS-safe ExPutt local connection
- Add local SQLite storage for R10 shots, ExPutt putts and practice sessions.
- Import the previous JSON shot/session files once when the new database is empty; preserve original files.
- Persist each incoming shot/putt and its updated session count in one SQLite transaction.
- Add ExPutt RG Rust FFI core using the exact `threeputt 0.3.1` dependency, with manual local IP, TCP/ZMTP 2.0 on port 8889, keepalive and putt events.
- Do not use UDP broadcast discovery on iOS because receiving broadcast requires Apple's multicast entitlement; the app does not assume entitlement approval.
- Add a separate ExPutt screen with manual IP entry, handedness, readiness-gated mat re-detection, connection status and protocol diagnostics.
- Retain all 16 raw ExPutt values; mark unconfirmed/unknown measurements explicitly.
- Record ExPutt event receipt time locally; do not imply that the device provides an impact timestamp.
- Add explicit R10 release/resume handoff for Awesome Golf's single-active-R10-connection limit.
- Add Rust FFI tests and iOS Simulator XCTest coverage; CI execution and physical-device validation are pending.
- Build a device + simulator ExPutt XCFramework and package the full app for Swift Playgrounds on iPad without a Mac; CI artifact validation is pending.
- Add a no-Terminal iPad hardware test guide.

## 0.1.3 (build 5) — Test-isolatie
- Maak de shot-history store configureerbaar met een opslagmap, zonder de standaard app-opslaglocatie te wijzigen.
- Isoleer shot- en sessieopslagtests in unieke tijdelijke mappen; tests raken daardoor geen echte appgegevens.
- Voeg een test toe voor het laden van een nog niet bestaande shot-history.
- CI moet deze wijzigingen nog uitvoeren; er wordt geen geslaagde iOS-test geclaimd.


## 0.1.3 (build 4) — Local golf sessions
- Add local golf-session records with start/end timestamps and shot counts.
- Associate new R10 shots with the currently active session; shots outside a session remain in general history.
- Persist session history separately from shot history to preserve the existing shot-history JSON format.
- Reconcile session shot counts from persisted shot records at app launch without losing lifetime totals when the general shot history reaches its 500-shot cap; unfinished sessions are closed on restart.
- Keep existing shot-history JSON backward compatible by making the new session link optional.
- Save each shot before updating its session count to avoid counting a shot that failed to persist.
- Add session persistence and legacy shot-decoding XCTest coverage. CI execution is pending.

## 0.1.2 (build 3) — Persistence testability
- Add an iOS Simulator XCTest target for the local shot-history store.
- Verify JSON persistence round-trips IDs, timestamps, metric values, units and provenance.
- Verify an empty history can be persisted and restored.
- Reject non-finite or missing metric values, including spin, as unavailable before persistence.
- Add third-party MIT notices for the pinned R10Kit dependency.
- Extend CI to run the simulator unit-test target after the app build.
- No new live-mode demo data or synthetic shot generation added.

## 0.1.1 — Audit remediation
- Correct duplicate filtering so an R10 shot counter restarting after reconnect does not reject new-session shots.
- Add canonical persisted R10 shot records with per-field provenance.
- Store up to 500 latest shots in the app's local Documents directory using atomic writes.
- Restore shot history on app launch.
- Ignore repeated device shot IDs.
- Preserve R10 spin calculation provenance; mark non-measured spin as derived.
- Simulator build succeeded in GitHub Actions run #3 (commit af42a5401cdcee6b001c036df031523e59bf6ac6). No physical device test was performed.
