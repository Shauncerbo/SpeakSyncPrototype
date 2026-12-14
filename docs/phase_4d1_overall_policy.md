# Phase 4D.1 provisional Overall Score

Policy `phase4d1.overall-weighted-v1` combines compatible P1 pace policy
`phase4b3.p1-proportional-v2` (25%), final-transcript filler policy
`phase4c.filler-bounded-linear-v1` (30%), posture (25%), and estimated
camera-facing orientation (20%). Values are kept as doubles without rounding
until display. The policy requires all monitors enabled, a usable final
transcript, positive session duration, valid component values, and compatible
score and policy metadata. Missing components are not reweighted or set to zero.
The researcher-defined score is provisional, not academically validated.

Visual components are ratios of tracked acceptable/facing microseconds to
tracked valid-pose/valid-face microseconds. Analysis uses the existing
MediaPipe classification rules, sample-gap continuity checks and operational
minimum of three valid seconds for each visual component. The minimum is not
evidence that coverage is pedagogically sufficient, and thresholds require
physical-device calibration. Missing landmarks and interrupted intervals are
excluded from denominators. Camera orientation is not eye contact. Framing is
not a separate score. Scores are not reconstructed from rounded percentages.

The four new raw-duration fields preserve the exact `Duration` microsecond
resolution captured by the trackers; they do not imply the camera is sampled
continuously or that the measurement is scientifically accurate. Reports from
earlier versions have no raw-duration evidence and are not automatically
rescored. Legacy integer scores are never treated as the new result. Before
display, the saved overall score, policy, components, and raw visual evidence
are checked for consistency. New fields 32–37 are nullable and all older Hive
indices remain unchanged. Older APKs may ignore or discard new fields on
rewrite and must not be used to modify new reports without compatibility work.

Phase 4D.3 adds nullable `speechAudioIncomplete` at field 38. When the user
muted the microphone or backgrounded the app during active rehearsal, speech and overall scores are
unavailable and the partial transcript is retained. Null on older records is
unknown, not proof that recording was complete; older records are not rewritten.
Their stored scores can still be viewed, but cannot be used for ranking.
This marker does not detect every operating-system audio interruption.

Phase 4D.2 subsequently adds provisional within-topic ranking and Best Attempt.
Overall-score trends and aggregate averages remain disabled. See
[Phase 4D.2](phase_4d2_ranking.md) for scope and eligibility.
