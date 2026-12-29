# Architecture decisions

1. Native iOS owns Bluetooth. Safari is not the hardware runtime.
2. Each device has its own adapter; all adapters emit a canonical GN shot model.
3. Every value records provenance: measured, derived, estimated, or unavailable.
4. Missing values stay missing. A practice swing without ball data is not a ball flight.
5. Physics computes trajectories from initial conditions and explicit environmental assumptions; animation only renders results.
6. Player data, sessions, shots, settings and course metadata are local-first.
7. Existing web prototype remains intact until native screens replace it.
