# Phase 4B.3: Revised pace policy

The active researcher-developed P1 policy is `phase4b3.p1-proportional-v2`.
WPM uses recognized words from the complete final transcript divided by the
actual rehearsal duration in minutes. Below 140 WPM is Slow, 140–170 inclusive
is Target / Effective, and above 170 is Fast. The P1 score is respectively
`100 * WPM / 140`, `100`, or `100 * 170 / WPM`; invalid or missing data is
unavailable. Calculations retain double precision and scores display two digits
after the decimal point. Live pace, coaching, and topic comparisons use the
same target boundaries. These researcher-designed criteria remain unvalidated.

Filler frequency retains its calculation and classifies values below 2 as Very
Low, 2 to below 6 as Low, 6 to below 12 as Elevated, and 12 or more as High.
At the end of Phase 4B.3, numerical Filler and Overall Scores and score-based
ranking were unavailable. Phase 4C subsequently added a provisional numerical
Filler Score. Phase 4D.1 adds a provisional Overall Score to individual reports;
Phase 4D.2 adds provisional within-topic ranking. See
[Phase 4D.2](phase_4d2_ranking.md).

Hive `PerformanceReport` type ID 5 retains all existing fields: the nullable P1
value remains at index 28, and new nullable `paceScoringPolicyId` at index 29
identifies a score created by the current policy. Old records lack that field;
their stored P1 values remain untouched and are shown as unavailable under v2,
even if their numerical value happens to match. Missing scores are not filled
in. WPM, classifications, filler measurements and coaching are recalculated
from saved transcripts using the current policy when history is viewed; they
are not a snapshot of historical classification. Older applications may ignore
field 29 and interpret field 28 under the old formula, or overwrite new metadata
if they rewrite records. Avoid downgrades without a backup and validation.

The rehearsal timing implementation is unchanged. The existing whole-second
duration rounding and microphone mute/recording-boundary limitations remain;
see [Phase 4B.1](phase_4b1_timing_and_builds.md). Physical Android and expert
validation remain necessary.
