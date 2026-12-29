# Changelog

## 0.2.0 (build 1) — GN Golf Bridge first integration slice
- Add local SQLite storage for R10 shots, ExPutt putts and sessions.
- Import the previous JSON shot/session files once when the new database is empty; preserve original files.
- Persist each incoming shot/putt and its updated session count in one SQLite transaction.
- Add ExPutt RG Rust FFI core using the exact threeputt 0.3.1 dependency, with UDP beacon discovery, TCP session, ZMTP framing, keepalive and measured putt events.
- Add separate ExPutt connection screen, local IP setting, handedness setting, connection status, firmware and last-event diagnostics.
- Preserve all 16 raw ExPutt values; mark unconfirmed/unknown measurements explicitly.
- Run R10 and ExPutt as independent adapters; no Awesome Golf external-putting integration is claimed.
- Add Rust protocol tests and iOS Simulator XCTest coverage.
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
