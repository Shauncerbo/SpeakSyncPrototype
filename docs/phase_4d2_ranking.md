# Provisional rehearsal ranking (Phase 4D.2, updated in Phase 6B)

Rankings are individual comparisons of saved, completed rehearsal reports,
not a student, school, or classroom leaderboard. Grouping requires the active
user ID, the existing normalized topic title, and speech type; missing owners
and records belonging to another UID are excluded. Saved session records with
no completed report remain visible as incomplete, unranked topic attempts;
they are not added to completed-report progress totals. Firebase UID filtering is
an application-level access boundary, not encryption or a defense against
someone with direct access to local storage. Demo and prototype records are
never rankable. Previously saved histories remain available to their owner.

Eligibility requires repository-loaded completed records, an explicit complete
audio-capture marker (field 38 is false), and a full-precision
Overall Score that passes the existing Phase 4D.1 component, policy, transcript,
monitoring, and visual-evidence validation. Supported policies are
`phase4b3.p1-proportional-v2`, `phase4c.filler-bounded-linear-v1`, and
`phase4d1.overall-weighted-v1`. Historical scores are not backfilled. A valid
zero is not treated as unavailable. Ranking is provisional and is not an
academically validated measure of public-speaking ability.

Phase 6B replaces the earlier recency-first tie-break with the researcher-
specified Section 2.3.2.6 sequence. Sort eligible attempts by these criteria,
in order, using full-precision values (no display rounding or tie epsilon):

1. Higher unrounded Overall Performance Score.
2. Lower unrounded filler frequency (occurrences per minute from the final
   transcript and actual duration).
3. Smaller distance from the 140–170 WPM target range: `140 − WPM` below
   140, zero within the inclusive range, and `WPM − 170` above 170.
4. Higher unrounded acceptable-posture percentage from precise valid pose
   durations, not the historical rounded integer percentage.
5. Newer rehearsal timestamp, only if all performance criteria tie.
6. Ascending session ID as the final deterministic fallback.

The existing complete-case eligibility policy already verifies the required
final WPM, filler frequency and precise posture evidence; no new score,
measurement rule, or Hive field is required. Missing evidence cannot be
substituted with zero. Timestamp and session ID are administrative ordering
criteria, not evidence of superior speech performance. Two displayed scores
can appear equal after rounding even when their full-precision values differ.
Best Attempt summaries explain exact or displayed top-score ties consistently
in Rehearsals, Topic Attempts and Progress.

Display scores to two decimals. A Best
Attempt is shown only with at least two eligible attempts. One eligible result
remains visible but prompts for another. Ranking and Best Attempt are derived
from current saved records rather than stored; no Hive schema changes were made.
Opening or rebuilding a topic screen re-derives its group. Session deletion is
handled when the saved-record state is refreshed. Chronological attempt numbers
are positions in the current sorted history; deleting an earlier record can
renumber later attempts. Rank positions and attempt numbers are separate.

Session details display posture and camera valid-time coverage as a proportion
of elapsed rehearsal time when new precise duration evidence is available.
Older records do not receive invented coverage. Three valid seconds remain an
operational availability floor, not a validated adequacy criterion: low coverage
can make a comparison unrepresentative. The policy does not impose a new coverage
percentage threshold. Camera-facing orientation is not eye contact.

Language, duration, reference script, and document name are not grouping keys.
Different conditions between attempts can affect comparability. Phases 5E and
6A added eligible score trends, first-to-latest comparisons and weighted
contribution insights; these use the same ranking eligibility without
introducing an overall-score average. All remain subject to further device
testing and expert validation.
