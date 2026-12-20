# SpeakSync — Phase 6A: Rehearsal Analytics and Ranking Enhancement

Historical verification report: the Phase 6A tie-break described below was
subsequently superseded by Phase 6B's performance-based ranking policy. See
[`phase_4d2_ranking.md`](phase_4d2_ranking.md) for the current sequence.

## Completion status

Phase 6A implementation and automated verification are complete. No new score
formula, scoring weight, Hive schema, AI model, authentication system, camera
analysis, speech-processing service, or dependency was introduced. No changes
were committed or pushed. Actual Android-device and academic validation remain
outstanding.

Reference methodology: the supplied Phase 6A requirements, the existing
`phase_4b3_pace_policy.md`, `phase_4d1_overall_policy.md`, and
`phase_4d2_ranking.md` policies, and the newest numbered manuscript found in
Downloads, `ACM_Ranain_Cerbo_Sebellino (9).pdf` (December 15, 2026, 22 pages).
The PDF text was extracted for methodology and implementation-status checks;
the PDF itself was not edited or re-rendered. The Phase 6A prompt supplied the
three hypothetical scoring examples used below.

## Existing implementation and changes

| Requirement | Before Phase 6A | After Phase 6A |
| --- | --- | --- |
| Account isolation and storage | Firebase UID filters and local Hive history already exist. | Retained; descriptive and topic analytics use an explicit owned/completed/saved/non-demo/non-prototype gate. |
| Practice activity | Completed count, total time and seven-day frequency were present. | Compact four-metric activity card includes average duration and clearer valid-duration handling. A speech-type distribution chart uses actual completed counts. |
| Topic grouping | Normalized title and speech type within a UID; By Topic and All Attempts views already exist. | Retained. Topic views distinguish total recorded attempts, completed saved attempts and eligible overall scores. Latest attempt number is shown explicitly. |
| Repeat topic | Existing Practice This Topic Again workflow preserves title, type and reference details. | Retained, including chronological attempt numbering and independent report saves. |
| Single attempt | The comparison panel could show first and latest values from the same rehearsal. | Performance Baseline replaces self-comparison. Available component/overall scores and raw measurements are shown once on Progress; Topic Attempts identifies its historical attempt card as the baseline. No rank or Best Attempt is assigned without two eligible scores. |
| Multiple attempts | Existing score trends and raw measurement comparisons used first/latest endpoints. | Performance Changes presents score deltas and raw measurement comparisons separately, with neutral, improved and declined states. Missing endpoints are not substituted. |
| Charts | Saved, compatible scores plotted chronologically; unavailable values represented as gaps. | Retained with balanced metric-selector rows, improved single-score/empty states, and a bounded window that keeps an older valid score visible if the latest six attempts are all unavailable. |
| Weighted insights | No decomposition of the overall change. | Deterministic four-component contribution breakdown when both overall scores and all four component scores are eligible. Largest positive contribution and declined components are identified. |
| Ranking | Existing full-precision ordering and policy-compatible eligibility. | Preserved ranking formula and tie-break; incomplete attempts now explicitly fail the shared saved/completed gate as well as the existing storage/scoring checks. |
| Weekly goal | Home counts practice activity independent of scores. | Unchanged. |

### Analytics availability

Descriptive activity is derived only from genuine, locally stored completed
reports belonging to the current UID. It does not require an Overall Score.
Duplicate session IDs are counted once. Demo/prototype/incomplete/temporary
reports are excluded from these totals but remain in their existing applicable
history views. Positive recorded durations contribute to practice time and its
average; if some durations are missing or non-positive, the UI states how many
were available. Future-dated records do not count toward the last seven days.
Speech-type counts are normalized for case and whitespace; an older unknown
type is shown separately rather than being misclassified. The existing weekly
goal is not a scoring input.

`TopicAttemptGroup.completedAttempts` determines the baseline state without
renumbering the full history. A single completed attempt remains a baseline
even if incomplete records are also in that group. The component display uses
the existing scoring evaluator; unavailable values remain null. Older
recordings without a completeness marker can retain historical measurements,
but those speech measurements are not used for new comparative analytics.

When a group has multiple completed attempts, comparisons continue to use the
actual chronological first and latest records (including their unavailable
states), not the nearest eligible replacements. Raw delivery comparisons
require genuine saved completed endpoints; comparable speech additionally
requires explicitly complete audio capture. Visual comparisons can remain
available when speech/overall scores are not. When an endpoint is missing or
ineligible, ranking may still be available among other eligible records, but
first-to-latest contributions remain unavailable. All attempts remain visible.

## Methodology verification

The source in `lib/services/performance_scoring.dart` and
`lib/services/speaking_pace.dart` matches the supplied operational rules. The
scoring files were not modified.

| Component | Existing calculation retained |
| --- | --- |
| Pace | Positive finite final WPM: `100 × WPM / 140` below 140; 100 within 140–170 inclusive; `100 × 170 / WPM` above 170. |
| Filler | `clamp(100 − 5 × fillers/minute, 0, 100)` from an eligible complete final transcript. |
| Posture | Acceptable measured pose-analysis time divided by valid pose-analysis time, multiplied by 100. |
| Camera | Estimated camera-facing measured time divided by valid face-analysis time, multiplied by 100; not actual eye contact. |
| Overall | `(Pace × 0.25) + (Filler × 0.30) + (Posture × 0.25) + (Camera × 0.20)`. Requires all valid components and compatible stored policy/measurement evidence. Missing components are never reweighted or assumed to be zero. |

The raw speaking-pace comparison retains the existing distance-to-target
approach (not whether WPM merely increased), lower filler frequency is treated
as a favorable measured change, and higher acceptable-posture and estimated
camera-facing percentages as favorable visual changes. The existing raw
comparison tolerance/display precision is retained. Score trend differences
use compatible unrounded scores; their display is rounded to two decimals.

The current policies remain `phase4b3.p1-proportional-v2`,
`phase4c.filler-bounded-linear-v1`, and `phase4d1.overall-weighted-v1`.
Existing score provenance and completeness rules remain in force. The visual
minimum of three valid seconds is an operational availability floor, not an
academically validated coverage threshold.

Ranking is saved-completed/non-demo/non-prototype, same UID + normalized title
and speech type, requires explicitly complete speech capture and a revalidated
overall score. At least two eligible attempts are needed for rank/Best Attempt.
The existing comparator orders descending full-precision score, then newest
timestamp, then ascending session ID; no explicit tie-break rule was found in
the extracted December manuscript text. That documented implementation rule
has therefore been preserved, not replaced with an unapproved criterion.

### Weighted change test fixture

This is hypothetical test data from the Phase 6A prompt, represented by
internally consistent synthetic measurement evidence in
`test/phase_6a_analytics_test.dart`. No examples were inserted into production
history. The final values below are verified automated expectations/results,
not a student recording or academic validation.

| Attempt | Pace | Filler | Posture | Camera | Overall | Rank |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 70 | 60 | 60 | 55 | 61.50 | 3 |
| 2 | 80 | 75 | 80 | 70 | 76.50 | 2 |
| 3 | 100 | 90 | 95 | 85 | 92.75 | 1 |

| Contribution | Calculation | Weighted change |
| --- | --- | ---: |
| Pace | `(100 − 70) × 0.25` | +7.50 |
| Filler | `(90 − 60) × 0.30` | +9.00 |
| Posture | `(95 − 60) × 0.25` | +8.75 |
| Camera-facing | `(85 − 55) × 0.20` | +6.00 |
| Total | `92.75 − 61.50` | **+31.25** |

`TopicScoreTrends.insights` uses the existing scoring weights to calculate
unrounded contributions. Their sum must agree with the unrounded stored
overall difference within the existing per-endpoint score-validation tolerance
plus floating-point noise (2.1e-9 total). If not, insights are unavailable.
Only the display values are rounded. Filler is the largest positive
contribution in the fixture, and no component declined. Additional tests
cover declines, mixed signs, equal scores, missing endpoints and genuine zero
component scores. The UI makes no claim that practice caused an improvement.

## Modified files

- `lib/services/rehearsal_activity.dart` — new read-only descriptive metrics.
- `lib/widgets/rehearsal_activity_panel.dart` — compact activity layout and
  speech-type distribution bars without hypothetical values.
- `lib/services/topic_attempt_tracking.dart` — shared completed-saved eligibility,
  baseline count, saved raw comparisons and explicit incomplete-rank exclusion.
- `lib/services/topic_score_trends.dart` — reused eligibility and added weighted
  contribution calculations with consistency checks.
- `lib/widgets/topic_progress_analytics.dart` — single baseline, balanced metric
  selector, chronological trends, Performance Changes and weighted Insights.
- `lib/screens/progress_screens.dart` — activity and topic UI integration,
  baseline/history presentation and consistent delivery-change terminology.
- `test/phase_6a_analytics_test.dart` — twelve new automated tests for activity,
  baseline, scores, ranking, weighted insights, missing/zero results and layout.
- `test/phase_4d1_overall_scoring_test.dart` — optional incomplete fixture flag.
- `test/progress_dashboard_test.dart` — updated baseline and insight assertions.
- `test/scoring_integrity_test.dart` — updated empty/prototype UI assertions;
  continued checks that fabricated legacy scores are not plotted.
- `docs/phase_6a_analytics_report.md` — this report.

Rehearsals navigation, the two list segments, practice setup, authentication,
Hive model/adapters/repository, Whisper, MediaPipe, speech lexicon, scoring
services and reports are unchanged. No dependency or production test fixture
was added.

## Verification results

| Check | Observed result |
| --- | --- |
| Dart formatting | Passed on the changed Dart files. |
| Whitespace check | `git -c core.safecrlf=false diff --check` passed. |
| Flutter analysis | `flutter analyze --no-pub`: no issues found. |
| Complete regression suite | `flutter test --no-pub --reporter expanded`: **833 passed, 0 failed; no skipped tests reported**. Previous baseline: 821 passing tests. |
| Android debug build | `flutter build apk --debug --no-pub`: succeeded; `build/app/outputs/flutter-apk/app-debug.apk`. |
| Physical-device tests | Not executed. |
| External transcription/Firebase requests | Not executed as part of Phase 6A verification. |
| Academic validation or real student trials | Not executed. |

A focused test run found an expansion tile reading a scroll offset as a
stored expansion state when switching topics. Topic/owner-specific page
storage keys fixed that regression. The final complete suite passed, including
existing Hive reopen/account-switch, historical compatibility, scoring,
rehearsal/alert, and responsive layout tests. The APK is a build verification
artifact without private transcription configuration; use the existing local
`.env.json` for actual Android speech-provider testing.

## Manuscript alignment and recommended revisions

The extracted December 15 manuscript and supplied Phase 6A formulas agree
with the implemented scoring method. The discrepancy is primarily the
manuscript's implementation-status wording, not the formulas. The current
PDF uses Table 8 for Users (page 17), so the prompt's hypothetical example
should not be described as a verified reproduction of that specific PDF table.

- Pages 5, 7–9 (scope and functional requirements, especially topic-based
  tracking), and pages 12–17 (system analysis and scoring methodology): change
  statements that numerical Filler/Overall Scores and topic ranking are
  pending or unavailable to conditional provisional implementation. Retain
  the expert/physical validation limitations and no-score policy for missing
  data. Document the two-eligible-attempt ranking and tie-break policy.
- Equation 1 (page 14), Equation 3 (page 15), Equation 5 (page 16), and visual
  scoring equations 6–7/Table 7: no formula revision is needed for Phase 6A.
  Explain the operational valid-time minimum and compatibility rules instead
  of implying all sessions always receive a score.
- Figure 5 (page 14): update the pending numerical Filler Score wording. The
  speech-analysis pipeline remains unchanged.
- Table 10, Performance Report (pages 17–18): the displayed key-field list
  is abbreviated; if its numbers are meant as Hive field indexes, they must
  be corrected against the adapter. `proportionalPaceScore` is at 28,
  `paceScoringPolicyId` at 29, `numericalFillerScore` at 30,
  `fillerScoringPolicyId` at 31, `numericalOverallScore` at 32,
  `overallScoringPolicyId` at 33, exact visual-time evidence at 34–37,
  and `speechAudioIncomplete` at 38. The integer legacy Overall Score must
  not be described as the current numerical score. Phase 6A needs no new
  field indexes. Tables 11–12's language-mode descriptions should distinguish
  the current Automatic recognition configuration from historical choices.
- Figure 6/system architecture and related explanation (pages 19–20):
  describe UID-scoped local retrieval, normalized grouping, compatible-score
  checks, baseline/first-to-latest analytics, and derived ranking/insights.
  No cloud database or additional AI pipeline is introduced.
- Figures 7–11 (pages 20–21), especially Figure 9 Performance Report,
  Figure 10 Progress Dashboard and Figure 11 Topic-Based Rehearsal Tracking
  and Ranking: replace outdated prototype screenshots with the current UI,
  describe actual conditional scores and analytics, and label any numerical
  examples as hypothetical. Figure 10 should show counts, duration,
  distribution, score trends, baseline versus changes, and weighted insights.
  Figure 11 should show historical attempt numbers separately from rank and
  Best Attempt. Do not describe overall-score averages as implemented.

## Remaining limitations and physical Android checklist

- [ ] Use a consented test account and save at least three real rehearsals of
  one topic. Open By Topic, All Attempts and each saved report; verify repeated
  practice starts a separate attempt with the original locked speech details.
- [ ] Check the completed counts, total and average duration, seven-day
  frequency and speech-type distribution against the saved report durations
  and dates. Verify account switching and app restart preserve UID isolation.
- [ ] Start with a single complete attempt and a partial/missing-score
  attempt; verify baseline and no unsupported ranking. Then add two compatible
  eligible scores and verify the highlighted best and chronological numbering.
- [ ] Compare actual first/latest values, including a decline, no change,
  zero-valued measurement and unavailable score. Verify raw comparisons remain
  available when another component prevents an overall score.
- [ ] Check weighted contributions and that displayed rounding may cause a
  small apparent rounding difference; use unrounded results for verification.
- [ ] Check narrow Android screens, large accessibility text, portrait and
  landscape rotation, all five selector options, expansion state, chart gaps,
  older valid score visibility, and reduced-motion behavior.
- [ ] Validate microphone/camera measurement reliability, actual network/API
  behavior, and visual coverage under realistic rehearsal conditions. None of
  those hardware or recognition checks is established by widget tests.

Scoring, ranking, filler dictionary interpretation, and the adequacy of
visual-analysis evidence remain provisional. Rehearsals conducted with
different conditions are not controlled research comparisons, and the
weighted explanations do not establish causality. The new analytics do not
backfill missing historical data or create student competition.

Stop after Phase 6A and wait for researcher approval before another phase.
