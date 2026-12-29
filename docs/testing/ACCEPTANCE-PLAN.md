# Acceptance plan

## Hardware gate
- [ ] App builds and launches on supported iOS device.
- [ ] Bluetooth permission and powered-off states are handled.
- [ ] R10 discovery, connect, handshake and disconnect work.
- [ ] Reconnect after range loss and app background/foreground works.
- [ ] Battery/model/firmware displayed only if supplied.
- [ ] One real ball strike creates exactly one record.
- [ ] No-ball practice swing is separately classified.
- [ ] No synthetic values appear in live mode.

## Data gate
- [ ] Raw units and normalized units checked.
- [ ] Missing values remain missing.
- [ ] Spin provenance preserved.
- [ ] Session and shot records survive restart.

## Physics gate
- [ ] Trajectory uses measured launch conditions and declared assumptions.
- [ ] Wind, gravity, drag and spin parameters documented.
- [ ] Calibration dataset versioned.
- [ ] Carry, apex, landing, bounce and roll compared with reference data.
- [ ] Error bands reported; no false precision.

## Product gate
- [ ] Range, putting, course play and scorecard tested independently.
- [ ] Putting uses a separate roll/slope/hole-capture model.
- [ ] Every release has rollback and a device/firmware/iOS test record.
