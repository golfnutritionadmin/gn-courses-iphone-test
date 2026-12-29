# Changelog

## 0.1.1 — Audit remediation (in progress)
- Correct duplicate filtering so an R10 shot counter restarting after reconnect does not reject new-session shots.
- Add canonical persisted R10 shot records with per-field provenance.
- Store up to 500 latest shots in the app's local Documents directory using atomic writes.
- Restore shot history on app launch.
- Ignore repeated device shot IDs.
- Preserve R10 spin calculation provenance; mark non-measured spin as derived.
- This version is not yet device/build validated.
