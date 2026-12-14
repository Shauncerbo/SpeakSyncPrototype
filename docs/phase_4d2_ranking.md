# Phase 4D.2: provisional rehearsal ranking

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

Sort eligible scores by unrounded Overall Score descending, then timestamp
descending, then session ID ascending. Display scores to two decimals. A Best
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
Different conditions between attempts can affect comparability. The feature
does not calculate overall-score trends or averages and is subject to further
device testing and expert validation.
