# Phase 4D.3 integration and manuscript-alignment notes

These notes distinguish source-code behavior and automated checks from device
verification. They do not assert a physical-device test, academic validation,
or deployment readiness. See `phase_5a_physical_device_checklist.md` for the
unexecuted Phase 5A cases.

## Scoring inventory

| Equation | Implementation | Method |
|---|---|---|
| 1 Overall | `lib/services/performance_scoring.dart`, `weightedOverall` | 25% pace, 30% filler, 25% posture, 20% camera-facing; all required. |
| 2 WPM | `lib/services/speaking_pace.dart`, `SpeakingPace.fromTranscript` | Final recognized words divided by actual elapsed minutes. |
| 3 Pace | `PerformanceScoring.proportionalPaceScore` | 140–170 WPM target; proportional below/above. |
| 4 FPM | `lib/services/filler_analysis.dart`, `FillerAnalysis.perMinute` | Matched final-transcript occurrences divided by elapsed minutes. |
| 5 Filler | `PerformanceScoring.boundedFillerScore` | `max(0, 100 - 5 * FPM)`. |
| 6 Posture | `PerformanceScoring.preciseVisualScore`, Pose tracker | Acceptable / valid Pose time; missing intervals excluded. |
| 7 Camera | `PerformanceScoring.preciseVisualScore`, Face tracker | Facing / valid Face time; head orientation, not eye contact. |

Policies are `phase4b3.p1-proportional-v2`,
`phase4c.filler-bounded-linear-v1`, and `phase4d1.overall-weighted-v1`.
Weights and classifications are researcher-defined and provisional. Both
visual analyses currently have an operational three-second valid-data floor;
that floor is not academically validated coverage. Camera framing is separate
from camera-facing score and is not a physical-distance measurement.

## Data, history and behavior

`PerformanceReport` Hive type ID 5 retains legacy integer scores and nullable
fields 28–37 for the current scores, policy IDs, and precise visual durations.
Phase 4D.3 adds nullable `speechAudioIncomplete` at index 38. Explicit mute or
backgrounding during an active rehearsal marks the capture potentially
incomplete; the partial final transcript remains viewable, but pace, filler,
and overall scores and ranking are unavailable. Null on old records means the
integrity status was not recorded. Historical scores remain visible, but attempts
with unknown capture integrity are excluded from ranking. Historical reports are
not rewritten or backfilled; completeness cannot be established retrospectively.
Other OS/recorder interruptions may not generate a detectable lifecycle event.

Prepared and Persuasive accept typed or extracted PDF/DOCX/TXT reference text;
scanned PDFs without extractable text are unsupported. Impromptu needs no
script. Comparison describes wording differences, not factual correctness.
Full audio is transcribed by Groq-hosted Whisper; optional live chunks use a
separate near-real-time path and never supply the final score. Local dictionary
matches can include meaningful words and Whisper may miss spoken fillers.

`RehearsalSession.userId` links reports to a local UID. Topic ranking requires
the active UID, normalized title, speech type, saved complete evidence, and
compatible policies. Full-precision scores are sorted descending; ties use
newest date, then ascending session ID. Best Attempt requires two eligible
attempts. Incomplete session records remain visible but unranked. No cross-user
leaderboard or score-based aggregate trend is implemented. Account filtering is
not encryption or a comprehensive defense against direct device access.

## Remaining testing and deployment boundaries

Automated fake-recorder, service, widget, and Hive tests cannot establish real
microphone, camera, MediaPipe accuracy, operating-system interruption behavior,
transcription accuracy, or Firebase behavior on physical phones. Speech capture
may differ from elapsed time during interruptions; WAV and AAC behavior must be
checked on actual devices. The session duration uses the existing stopwatch and
rounds up to whole seconds for storage. Thresholds, coverage, fairness, and
pedagogical usefulness require device testing and expert review.

Before a 15–30 student distribution, address server-side Groq key protection,
authenticated requests, rate/usage limits, provider capacity, Android release
signing, privacy and consent, secure release APK generation and controlled
distribution, and a production security review. A directly distributed APK can
still expose embedded client-side credentials. The repository's current `.env`
define mechanism is for local configuration, not secure secret storage.
