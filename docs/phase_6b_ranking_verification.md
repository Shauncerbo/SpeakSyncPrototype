# SpeakSync — Phase 6B ranking policy and Android test preparation

## Completion and manuscript reference

Phase 6B is implemented and automated verification is complete. Physical-device
testing, live provider testing, student testing and academic validation were
not performed. Phase 6A's uncommitted work was preserved; no commit or push
was performed.

The researcher supplied the exact Section 2.3.2.6, page 17, ranking sequence
from `ACM_Ranain_Cerbo_Sebellino (3)(1).pdf` in the Phase 6B request. The exact
named PDF could not be located in the inspected project and user document
locations. The PDF inspection workflow was therefore limited to locating the
referenced file, and the explicit ranking criteria in the request were used
as the authoritative implementation specification. The latest manuscript's
exact wording, page layout and any other changes could not be independently
verified. The December 15 PDF checked in Phase 6A previously still described
numerical Filler/Overall Scores and ranking as pending; that is a historical
finding, not a claim about the newer unavailable manuscript.

## Previous and corrected policy

Before Phase 6B, `TopicAttemptTracking.compareRanking` sorted by unrounded
overall score descending, timestamp descending, then session ID ascending.
Equal overall scores could consequently favor a newer attempt even if its
filler frequency or other performance evidence was worse.

The corrected policy in `lib/services/topic_attempt_tracking.dart` is:

| Priority | Comparison | Preferred value |
| --- | --- | --- |
| 1 | Unrounded Overall Performance Score | Higher |
| 2 | Unrounded fillers per minute | Lower |
| 3 | Unrounded distance of WPM from the target range | Smaller |
| 4 | Unrounded acceptable-posture percentage | Higher |
| 5 | Rehearsal timestamp | Newer |
| 6 | Session ID | Ascending |

Distance is `140 − WPM` below 140 WPM, `0` between 140 and 170 inclusive,
and `WPM − 170` above 170 WPM. It is shared with the existing raw pace
comparison. Overall and subsequent performance criteria are compared without
display rounding or an epsilon. Mathematically equal signed-zero values tie.
Administrative timestamps and IDs are consulted only after all preceding
performance criteria tie; they do not imply superior speech performance.

### Evidence and eligibility review

The existing eligibility rules already guarantee the three required
tie-breaking measurements, so no scoring-policy change or schema migration
was necessary:

- `PracticeSession.rankableOverallScore` requires an explicitly complete
  speech capture and excludes prototype/demo records.
- `PerformanceScoring._pace` verifies positive finite WPM from the final
  transcript and duration, the stored compatible P1 policy and consistency
  of the stored score.
- `PerformanceScoring._fillers` verifies a recognized transcript, positive
  duration, finite nonnegative rate, saved filler counts, compatible filler
  policy and consistency of the stored score. The comparison uses the raw
  frequency, not the bounded numerical Filler Score (different frequencies
  can both produce a valid zero Filler Score).
- `PerformanceScoring.evaluate` requires all four compatible component
  scores and precise visual evidence before an Overall Score can be valid.
  `_posture` validates the precise acceptable/valid duration ratio. The
  ranking uses `PerformanceScoring.preciseVisualScore` over those same
  microsecond durations, not the rounded integer posture field.

`TopicRankingEvidence` is a read-only runtime comparison key. The extraction
of its values defensively rejects absent or invalid evidence, rather than
substituting zeros. Those values are already implied by valid overall-score
eligibility, so this is not a new eligibility criterion. Grouping by current
owner UID + normalized speech title + speech type, the completed/stored gate,
policy compatibility, the two-eligible-attempt minimum, chronological history
and unavailable-record handling are unchanged. Nothing is backfilled or
written to Hive by the ranking calculation.

### UI consistency

`TopicAttemptGroup.rankedAttempts`, `bestAttempt`, and the tie explanation
are the shared source used by Rehearsals, Topic Attempts and Progress. When
leading overall scores are exactly equal, the summary explains which
performance criterion or administrative fallback resolves the tie. When
different unrounded scores display the same value to two decimals, the note
explains that ranking uses full precision. The full topic ranking also
describes all tie-breaking criteria. Chronological attempt numbers do not
change when rank changes. Phase 6A baseline, activity counts, charts,
Performance Changes and weighted contribution insights remain operational.

No scoring formula, threshold, weight, model field, adapter, repository,
authentication, transcription, MediaPipe or coaching implementation was
changed. The overall weights remain 25% pace, 30% filler, 25% posture and
20% camera-facing. The Phase 6A hypothetical reference test still produces
overall scores 61.50, 76.50 and 92.75 (ranks 3, 2 and 1), overall difference
+31.25, and weighted changes +7.50, +9.00, +8.75 and +6.00. All examples are
test fixtures only, never production records.

## Files modified in Phase 6B

- `lib/services/topic_attempt_tracking.dart` — ranking evidence, sequential
  comparison, shared distance function and tie explanations.
- `lib/screens/rehearsals_screen.dart` — tie explanation on topic summary.
- `lib/screens/progress_screens.dart` — tie explanation in the topic Best
  Attempt banner and ranking policy description.
- `lib/widgets/topic_progress_analytics.dart` — same tie explanation in Progress.
- `test/phase_4d2_ranking_test.dart` — updated comparator calls and rounded-score
  tie explanation regression.
- `test/phase_6b_ranking_test.dart` — ten added tests, including raw zero-score
  filler-frequency ordering, exact ties and precise posture, endpoint
  eligibility/isolation and a persisted Hive reopen plus Rehearsals/Progress
  consistency check on a narrow, large-text screen.
- `docs/phase_4d2_ranking.md` — updated current ranking policy.
- `docs/phase_6a_analytics_report.md` — historical report marked as superseded
  for the tie-break only; earlier test evidence retained.
- `docs/phase_6b_ranking_verification.md` — this report.

Other modified files in the working tree are retained Phase 6A work, not
additional Phase 6B changes.

## Verification results

| Check | Observed final result |
| --- | --- |
| Dart formatting | Passed on all changed Dart files. |
| Whitespace check | `git -c core.safecrlf=false diff --check` passed. |
| Flutter static analysis | `flutter analyze --no-pub`: No issues found. |
| Complete automated regression suite | `flutter test --no-pub --reporter expanded`: **843 passed, zero failures; no skipped tests reported** (833 previous baseline + 10 new tests). |
| Configured debug APK | `flutter build apk --debug --no-pub --dart-define-from-file=.env.json`: succeeded. |
| Read-only final artifact configuration check | Expected local provider credential detected in the APK's debug kernel; value not displayed. |
| Physical Android installation/device testing | Not executed. |
| Live Firebase/transcription API testing | Not executed. |
| Expert or student testing | Not executed. |

The initial focused integration tests passed. Adding a small-screen test
revealed that the topic list tile was lazily built below the viewport; the
test now scrolls the tile into view before asserting it. An intermediate
analysis run reported six brace-style lints; those were fixed, formatted and
all final checks repeated. The final analysis, complete suite, configured
build and artifact check all passed.

## Android test preparation

Local `.env.json` was found, parsed successfully, and verified to configure
DeepInfra with its required credential present. The file is ignored and
untracked. No credential was printed, copied into source, committed, or
uploaded. The final build invocation used the file directly. The debug APK
kernel was checked locally for the expected credential without printing it.
This confirms configuration was incorporated, not that the provider's
credentials, quota, or runtime requests have been independently validated.

Local artifact:

`C:\SpeakSync_Flutter\build\app\outputs\flutter-apk\app-debug.apk`

**This APK embeds a private development credential and is for controlled local
testing only. Do not publish, upload, send, or distribute it.** A production
credential architecture remains outside this phase. If installing over a
compatible debug APK on the researcher's own device, use:

```powershell
adb install -r "C:\SpeakSync_Flutter\build\app\outputs\flutter-apk\app-debug.apk"
```

`-r` requests an update rather than an uninstall. If the installed APK uses
a different signing key, investigate and back up local records before taking
any destructive action. No installation command was executed here.

## Physical Android checklist — not yet executed

- [ ] Install the local configured debug APK on the researcher's own test
  phone, sign in to a verified consented test account, and confirm saved
  history survives the update and application restart.
- [ ] Verify new rehearsals retain the normal readiness/check/countdown flow,
  record audio, run genuine local visual analysis, and return final speech
  results with the configured provider. Test Live Feedback ON and OFF.
- [ ] Save one completed rehearsal: check the Phase 6A Performance Baseline,
  no ranking, and no self-comparison. Save another eligible same-topic/type
  attempt and check chronological labels separately from rank/Best Attempt.
- [ ] Open Rehearsals, Topic Attempts and Progress; verify the same winner,
  matching scores and phase 6A charts/insights. Reopen the app and confirm
  compatible prior records use the revised order without being rewritten.
- [ ] If naturally encountered, inspect equal displayed and exact overall
  scores; confirm the explanation is accurate and timestamp/ID fallback is
  administrative. Exact synthetic tie scenarios are covered by automated
  tests; do not fabricate real student results to force a tie.
- [ ] Check missing transcription, disabled monitors, incomplete recordings
  and unavailable visual evidence. No ineligible record should gain a rank.
- [ ] Switch between two test accounts and two topics/types. Verify no cross-
  student or cross-topic ranking. Check narrow and large-text layouts and the
  four-tab navigation.
- [ ] Verify actual device performance, recognition accuracy and network/API
  reliability using consented recordings. Separately validate the score and
  tie-break methodology with researchers and relevant experts.

Stop after Phase 6B. No GitHub push, deployment, or physical-device testing
was performed.
