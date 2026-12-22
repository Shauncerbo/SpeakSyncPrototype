# Phase 6C.3 — Transcription accuracy and visual analysis reliability

## Scope and baseline

Baseline: Git commit `a92b7e7` (856 passing tests reported for that revision). The researcher supplied device-observed posture coverage of 79.4% and face coverage of 53.0%. No original consented audio, manually verified reference, native frame timings, or landmark logs from those rehearsals were supplied. Consequently, the causes below are verified source defects and plausible contributing factors, not a reconstruction of the exact device measurements.

## Confirmed transcription findings and fixes

| Source finding | Correction | Boundary |
|---|---|---|
| `SpeakingPace` and `FillerAnalysis` tokenize transcript text; explicit ASR annotations can therefore count as speech. | `SpeechTranscript.clean` at new-response ingestion removes a narrow set of explicit bracketed/parenthesized labels (music, silence, background noise, laughter, inaudible, etc.). `GroqTranscriptionResult.speechOnly` handles labels split across timed words. | Actual unmarked expressions, unknown bracketed content, punctuation, code-switching, and intentional repetitions are preserved. Historical transcripts are not rewritten or reinterpreted by a changed tokenizer. |
| DeepInfra's previous segment-filter branch prevented finer word evidence from refining an already-filtered response. | Combine complete segment and word evidence. A remaining timed word sequence must be a lexical subsequence of the accepted segment text; removed text cannot be restored. Check original word coverage, retain original wording where possible. | Incomplete metadata cannot prove which actual words should be removed. No phrase blacklist or grammatical correction. |
| Text-only overlap matching could remove a genuine repeated filler or leave a duplicated boundary phrase. | The recorder still retains 750 ms context and writes the full recording exactly once. Live sends that context only after the immediately preceding request has complete, ordered, in-bounds word timing. If timing is missing, skip the ambiguous overlapped response and use fresh-only audio next time. | 10-second cadence is unchanged. No second request, no textual suffix/prefix deletion; live feedback may miss a chunk or a boundary syllable when timing is unavailable. Final results remain independent of live chunks. |
| Silence handling previously used flat PCM evidence and optional combined Whisper confidence. | Keep the conservative evidence checks, improve their combination and exclude annotation-only results. | No new uncalibrated loudness cutoff. Variable background noise and unsupported high-confidence hallucinations may still survive. A robust standalone VAD is not implemented; its accuracy and additional device workload need independent validation. |

The configured DeepInfra model is still `openai/whisper-large-v3` at temperature zero with automatic language recognition. The existing verbose JSON request and word/segment parameters remain unchanged. No live cloud tests or keys were used in this regression work. The previous [silence mitigation notes](transcription_silence_mitigation.md) describe the provider's optional confidence fields and their limitations. New accepted final text is the input to all existing word/filler counts, pace, scoring and script comparison. The full rehearsal duration, including pauses, remains the denominator. Historical records and scoring policies are untouched.

## Confirmed visual findings and corrections

- `practice_flow.dart` previously initialized the two native models after recording/time began. Model load delay therefore consumed real rehearsal time without possible coverage. Preload the same models during the 3-second countdown, without starting the image stream, microphone, or scoring clock. Reuse the in-progress initialization; allow safe recovery and teardown.
- The native worker previously ran Face in VIDEO mode, then Pose in LIVE_STREAM mode, and returned Face only when the asynchronous Pose callback or timeout completed the combined frame. Global pending-result state allowed a delayed/error callback to interfere with later work. `MainActivity.kt` now uses synchronous VIDEO calls for both tasks on the existing single background executor. Flutter's frame gate and the native atomic gate still allow one outstanding frame, with no accumulated inference queue. Per-task failures and malformed response parsing are isolated. Model assets, dimensions, visibility and confidence parameters are unchanged.
- Pose/framing time previously used response delivery timestamps, while Face used camera callback acquisition timestamps. Delays and failures could inconsistently affect time integration. Both now use the captured monotonic session timestamp, and existing gap bounds also guard stale results. A timestamped result must belong to the active rehearsal generation; neither a late response nor an interruption can create valid time.
- Pose continuity was not explicitly interrupted for all stops, camera toggles and transport failures. `PostureSessionTracker.interrupt/expire` break continuity and reset smoothing while retaining genuinely measured durations. Out-of-order samples are ignored. Face tracking likewise ignores out-of-order samples. During an in-flight frame, the watchdog clears stale UI without prematurely discarding acquisition-time continuity; the result is still subject to the normal freshness/gap checks.
- The previous aggregate latency and invalid-frame counts could not distinguish missing landmarks, geometry/visibility rejection, stale responses or native failures. New debug-only summary logging reports valid, missing, invalid-landmark, stale and native-error frame counts separately for each task, separate inference-time averages, native busy responses and transport failures. No images, landmark coordinates, raw audio or transcripts are logged by these additions.

## Measurement integrity and limits

The existing visual analysis cadence (300 ms admission interval), inference dimension (320), model confidence and visibility settings, face yaw/pitch rules, posture angular criteria, three-second availability floors, and 700 ms Pose / 1,200 ms Face gap bounds are unchanged. The corrected freshness and interruption handling may lower reported coverage where previous intervals lacked evidence. It is not intended to force higher percentages. Frame-count diagnostics are not coverage themselves: coverage remains valid measured time divided by actual elapsed rehearsal time. A 53% face coverage result is not evidence that the student looked away during the remaining 47%.

Face detail at a distance, lighting, model inference times, device thermal throttling, camera driver behavior and real landmark visibility remain possible contributors to missing coverage. Do not change resolution or detector thresholds based solely on these two reported coverage percentages. Measure reasons with the new diagnostics first. No numerical scoring, ranking, analytics, database schema, brand or saved-history changes have been made.

The existing posture analyzer requires both shoulder and both hip landmarks with visibility at least 0.6. Face analysis requires five in-frame facial landmarks, a usable transformation matrix and three valid orientation samples before a classified duration can begin. A missing face resets that warm-up window; intermittent visibility can therefore reduce face coverage more than pose coverage even when both detectors use the same camera. These requirements remain intact.

## Physical-device retesting checklist

Use a private APK showing phase `Phase 6C.3` in build information or run `flutter run --dart-define-from-file=.env.json`. Do not share the configured APK or private configuration publicly.

1. Repeat short and 2–3 minute rehearsals in quiet conditions, then with ordinary background noise. Use the same consented speech and manually verified reference where possible. Try leading/trailing silence, multiple internal pauses, soft fillers, repeated phrases and code-switching. Speak “Thank you for watching!” deliberately as a positive control. Compare accepted text, word count, WPM, filler count and score to the verified reference and actual rehearsal duration; no unsupported content should be treated as established measurement accuracy.
2. Compare Live Feedback ON/OFF. With ON, verify timely feedback and repeated fillers near the 10-second boundary. No overlapping duplicate requests or text should enter final saved results. With OFF, verify the complete recording still transcribes normally.
3. Test camera facing straight ahead with good lighting, face and waist/hips visible. Repeat the same duration and framing with posture only, face only, and both enabled. Capture the final `Rehearsal diagnostics` line and the separate `Pose [...] ; Face [...]` counts/timing lines. Compare coverage, startup delay, missing/invalid/stale counts and native busy/transport counts. These can identify the principal remaining reliability bottleneck.
4. Repeat on at least two Android phones, portrait/landscape, different lighting and reasonable distances. Test looking away, going out of frame briefly, pausing or toggling the camera, restarting, background/resume, and ending immediately. Missing/interrupted intervals must remain unavailable rather than scored as poor or good.
5. Verify no model inference before countdown finishes, no stale warnings after camera interruption, unchanged timers and final report measurements, same-topic ranking and history isolation. Check camera smoothness and audio reliability under simultaneous speech and visual analysis.

Record actual outcomes rather than reporting tests as device calibration. Native build success verifies compilation only; it does not establish that coverage improved, transcription is correct, or individual student results are valid.

## Files changed

- Android: `android/app/build.gradle.kts` (phase label), `android/app/src/main/kotlin/com/speaksync/speaksync_prototype/MainActivity.kt`.
- Flutter orchestration: `lib/screens/practice_flow.dart`.
- Transcription: `lib/services/speech_transcript.dart` (new), `lib/services/deepinfra_transcription_service.dart`, `lib/services/groq_transcription_service.dart`, `lib/services/live_filler_feedback_service.dart`.
- Visual analysis: `lib/services/face_attention.dart`, `lib/services/posture_analysis.dart`, `lib/services/posture_landmarker_service.dart`, `lib/services/posture_performance.dart`.
- Tests: `test/transcription_silence_test.dart`, `test/live_filler_feedback_service_test.dart`, `test/face_attention_test.dart`, `test/posture_analysis_test.dart`, `test/posture_performance_test.dart`, `test/shared_camera_landmarker_test.dart`.
- This report.

## Verification — 22 December 2026

| Check | Observed result |
|---|---|
| Dart formatting | Completed on modified Dart files |
| `flutter analyze --no-pub` | No issues found after correcting informational lint findings |
| `flutter test --no-pub --reporter expanded` | 870 passed, zero failures; 14 additional tests compared with baseline |
| `flutter build apk --debug --no-pub --dart-define-from-file=.env.json` | Passed; final artifact `build/app/outputs/flutter-apk/app-debug.apk`, 246,591,891 bytes, 22 December 2026 22:48:28 local time |
| Real DeepInfra inference, real audio accuracy comparisons, Android coverage measurement | Not executed; pending physical-device validation |

No commit or push performed. No private configuration or APK is staged for Git.
