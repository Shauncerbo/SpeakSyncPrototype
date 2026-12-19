# SpeakSync — Phase 5 final UI/UX verification

## Scope and status

Phase 5H is the final polish of the Phase 5A–5G interfaces. The application
code has been checked with automated tests and a fresh Android debug build.
Physical-device validation and academic validation remain outstanding. Existing
uncommitted work was preserved; no Git commit or push was performed.

| Phase | Implementation reviewed |
| --- | --- |
| 5A — Design foundation | Shared brand palette, typography, app theme, reusable layout and card widgets, original logo and Android launch assets. |
| 5B — Authentication | Splash/onboarding, login, registration, reset-password dialog, verification, persistent-account startup and recovery. |
| 5C — Home and navigation | Home practice action and summaries, recent reports, four navigation tabs and retained tab states. |
| 5D — Rehearsals | Same saved records in By Topic and All Attempts, topic details, repeat practice and individual reports. |
| 5E — Progress | Real practice totals, topic selector, eligible component and overall score trends, first-to-latest comparisons and provisional Best Attempt. |
| 5F — Guided setup | Speech Details, Monitoring Preferences, Device Check and camera/noise readiness, reference script validation and back navigation. |
| 5G — Rehearsal and reports | Countdown, timer, camera framing guide, live monitoring, controls, processing states, shared report summaries, measurement and score cards, coaching, transcript and report actions. |
| 5H — Final polish | Accessibility, recovery, navigation, contrast, unused UI cleanup and complete regression verification. |

## Fixes and files changed in Phase 5H

These are changes made in this phase, not all changes accumulated in the worktree during earlier phases.

| Files | Improvements |
| --- | --- |
| `lib/core/app_theme.dart` | Stronger contrast for small status text on light surfaces while retaining the established accent palette; standard route transitions honor reduced motion without changing normal platform transitions. Consistent light system bars. |
| `lib/screens/main_shell.dart` | Storage notices respect safe areas, remain scrollable in short viewports, and do not expose raw error details. Back from a secondary tab returns to Home. Hidden-tab tickers are disabled. Tutorial completion is associated with the account that opened it. |
| `lib/screens/authenticated_home.dart`, `lib/screens/email_verification_screen.dart` | Scrollable local-data recovery screen, accessible loading state, and a recoverable message for unexpected verification sign-out failures. Firebase operations remain the same. |
| `lib/widgets/app_tutorial.dart`, `lib/widgets/common_widgets.dart` | Reduced-motion tutorial steps and indicators, wrapping tutorial actions, shared accessible loading indicator, stronger banner/status/script-difference text contrast, and removal of the unused old session-card widget. |
| `lib/screens/practice_flow.dart` | Completed rehearsals remove stale setup/readiness routes; leaving an unsaved report requires confirmation. Document reading respects reduced motion, preview Back has a tooltip, and filler-count badges have stronger contrast. Removed the unreachable raw-video recording control; normal microphone and visual monitoring paths are unchanged. |
| `lib/screens/home_screen.dart`, `lib/screens/settings_screens.dart` | Explicit demo-record notice, scrollable dialogs, accurate readiness guidance and camera-facing terminology. Hid the alert-frequency selector because no monitoring controller consumes the saved preference; its existing Hive field and values are retained. Live Feedback remains operational. |
| `lib/screens/progress_screens.dart`, `lib/widgets/speaking_pace_card.dart`, `lib/widgets/filler_frequency_card.dart`, `lib/widgets/performance_scoring_panel.dart`, `lib/widgets/topic_progress_analytics.dart` | More legible measurement, warning, score and comparison text. No calculation, score eligibility or report data changes. |
| `lib/screens/dashboard.dart` (removed), `docs/SYSTEM_OVERVIEW.md` | Removed a confirmed-unreferenced legacy dashboard; `AuthenticatedHome`, `MainShell` and `HomeScreen` remain the actual dashboard path. Updated its documentation reference. |
| `test/phase_5h_polish_test.dart`, `test/widget_test.dart` | Added eight regressions covering contrast, reduced motion, storage warnings and recovery, account-verification errors, unused setting preservation, tab Back behavior, and an authenticated rehearsal-to-report-to-topic workflow. |

## Approved scoring and ranking review

Reviewed the existing `lib/services/speaking_pace.dart`,
`lib/services/performance_scoring.dart`, `lib/services/topic_attempt_tracking.dart`,
`lib/services/topic_score_trends.dart`, and `lib/models/practice_session.dart`
against `phase_4b3_pace_policy.md`, `phase_4d1_overall_policy.md`, and
`phase_4d2_ranking.md`. None of these implementation files was changed in
Phase 5H.

- **Pace:** Slow below 140 WPM, Target/Effective 140–170 inclusive, Fast above
  170. The P1 score is `100 × WPM / 140`, `100`, or `100 × 170 / WPM` respectively
  for positive finite WPM. Final WPM continues to use the full transcript and
  actual rehearsal duration.
- **Filler:** `clamp(100 − 5 × fillers/minute, 0, 100)` for an eligible final
  transcript. Localized lexicon and classifications are unchanged.
- **Visual scores:** acceptable-posture and camera-facing duration divided by
  corresponding valid-analysis duration. Three valid seconds per visual
  component remain the existing operational availability floor, not an
  academically established adequacy threshold. Missing landmarks are not poor
  performance. Camera-facing orientation is not eye contact.
- **Overall:** pace 25%, filler 30%, posture 25%, camera-facing 20%. All required
  components, compatible policy metadata and precise visual evidence must be
  available. Missing components are never assigned zero or reweighted.
- **Grouping:** active Firebase UID, normalized speech title and speech type;
  chronological attempt numbers remain separate from ranks. Only completed,
  repository-loaded, non-demo/non-prototype reports with explicitly complete
  audio capture and revalidated compatible overall scores qualify for ranking.
- **Best Attempt:** requires at least two eligible attempts; highest unrounded
  score wins, then most recent timestamp, then ascending session ID for ties.
  Numerical scores display two decimals. The UI continues to label scores and
  rankings provisional. Ineligible attempts remain in history as appropriate,
  without invented scores. Progress trends preserve gaps for unavailable
  measurements and do not replace missing first/latest endpoints.

The policy IDs, formulas, monitoring logic, Hive schema, Firebase operations,
speech transcription, script comparison and MediaPipe algorithms are unchanged.
These checks establish software consistency, not academic validity.

## Observed verification results

| Check | Result | Evidence |
| --- | --- | --- |
| Dart formatting | Passed | `dart format` on all 16 Dart files modified or added in this phase; zero formatting errors. |
| Whitespace validation | Passed | `git -c core.safecrlf=false diff --check` exited 0. |
| Focused regression run | Passed | 42 tests passed during development, before the last small polish changes. |
| Final Flutter analysis | Passed | `flutter analyze --no-pub`: No issues found. |
| Final complete Flutter test suite | Passed | `flutter test --no-pub --reporter expanded`: 816 passed, zero failures, no skipped tests reported. |
| Final Android debug build | Passed | `flutter build apk --debug --no-pub`: built `build/app/outputs/flutter-apk/app-debug.apk`. |
| Real Android devices | Not executed | No physical camera/microphone, OEM behavior or actual device frame-time measurements were performed. |
| Actual Firebase/Groq/DeepInfra traffic | Not executed | Automated tests use test doubles and synthetic fixtures; no live student speech was uploaded. |
| Academic scoring/recognition validation | Not executed | Requires consented recordings, manually verified transcripts and researcher/expert review. |

The final suite includes simulated small/large Android phones, tablets, iPhones
and iPads in portrait and landscape, safe-area and keyboard constraints, large
text, reduced motion, authentication and tutorial tests, live warning and
recording lifecycle coverage, Hive compatibility and UID isolation, scoring
boundaries, ranking and analytics. The added end-to-end widget test signs in
with fake authentication, completes setup, device check and countdown, ends a
rehearsal, confirms unavailable scoring, retains an unsaved report when Back
is cancelled, saves and reopens the topic, and prefills a repeat attempt. It
does not represent a real recorded/Whisper-analyzed student rehearsal.

The debug build was a compilation check without passing private environment
configuration. Use the project's existing local `.env.json` for real speech
provider testing; do not commit or distribute its credentials.

## Physical-device testing checklist — not yet performed

- [ ] Test installation, the original icon/logo, splash, onboarding and cold
  launch on small and large Android phones. Include an Android tablet if
  available. Rotate portrait/landscape, increase system font/display size,
  enable reduced motion and check that content, dialogs, navigation and controls
  remain readable and reachable. Observe scrolling and animation frame pacing.
- [ ] Register a consented test account, receive and open the actual Firebase
  verification email, resend when necessary, verify sign-in, exercise password
  reset, invalid credentials, network failure and logout. Restart the app and
  confirm persistent sessions and one-time tutorial behavior. Reopen Help.
- [ ] Verify four tabs, Android Back from secondary tabs, report navigation,
  saved report links and topic selection. Verify no cross-account access by
  signing into two separate test accounts on the same phone. Use separate test
  accounts and preserve existing histories.
- [ ] Check guided setup with a long title, all speech types, keyboard open,
  back/continue, duration choices through 15 minutes, and each monitoring
  setting. For Prepared/Persuasive, try typed scripts and TXT/DOCX/PDF uploads,
  including empty/scanned PDFs and extraction errors. Impromptu must not require
  a script.
- [ ] Deny and restore camera/microphone permissions, interrupt internet,
  retry Device Check, adjust the preview, test quiet/moderate/noisy rooms and
  the countdown cancel action. Verify setup time is excluded from the duration.
- [ ] During a real rehearsal check mic level, mute/resume, camera toggle,
  restart/cancel, end confirmation, screen-awake behavior and backgrounding.
  Confirm framing guide and top warning overlays are readable without covering
  controls. Check silent warning appearance/recovery with genuine Pose/Face
  results, missing landmarks, blocked lens, poor lighting and orientation.
- [ ] With the configured provider, check English/Filipino/Bisaya live filler
  and pace updates, Live Feedback OFF, delayed/failed requests and reconnection.
  Verify final speech results use the complete recording, not accumulated live
  chunks; muted/interrupted speech must not produce eligible speech/overall
  scores. Use consented speech and avoid publishing private transcripts.
- [ ] Compare the completed report and reopened saved report: WPM, filler
  counts and frequencies, posture/face percentages and coverage, scores,
  classifications, transcript, script comparison and coaching. Check missing
  values, actual zero measurements, save/loading/error states, unsaved Back and
  successful save after app restart.
- [ ] Save at least two eligible attempts of the same topic and speech type;
  check chronological numbers, provisional ranking/Best Attempt and all
  available score trends. Check a different topic/type, a missing measurement,
  older incompatible/unknown-capture record and another UID. Confirm no
  unrankable report obtains a rank and no historical report is rewritten.

## Remaining limitations

Phase 5 software implementation and automated verification are complete, but
actual Android camera/microphone and network behavior, rendering performance,
screen-reader announcements, device-specific insets, real Firebase delivery,
and speech-recognition accuracy require physical-device testing. The existing
visual thresholds, minimum coverage, scoring rules and ranking remain
provisional. Local UID filtering is not database encryption, and records do
not synchronize across devices. Cloud credential architecture and provider
availability remain separate deployment considerations. Older APKs should not
rewrite newer Hive records without compatibility verification and backup.

Stop after Phase 5H; do not begin another development phase without approval.
