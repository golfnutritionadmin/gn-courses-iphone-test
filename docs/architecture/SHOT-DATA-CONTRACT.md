# Canonical shot contract v1

Units: metres, metres/second, degrees, rpm, UTC timestamps.

Fields: stable shot ID; timestamp; device ID; shot type (practice/ballStrike/unknown); club speed; ball speed; launch angle; launch direction; total spin; spin axis; spin calculation provenance; carry; total distance; apex; flight time; landing angle.

Each numeric field has its own provenance: measured, derived, estimated, unavailable. Keep raw vendor values and normalized values. Reject NaN/infinity, duplicate shot IDs per session and invalid unit conversions. Do not compute a ball trajectory when required launch inputs are absent.

R10Kit club speed and ball speed are m/s. Ball metrics may be absent on practice swings. Preserve R10 spinCalcType; never relabel inferred spin as measured.
