# Changelog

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
