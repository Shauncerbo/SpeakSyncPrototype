# Phase 6D.1 — Home Dashboard Performance Overview

## Implementation

Home now retains Start Practice, the existing practice summary and weekly goal, and the Recent rehearsal report link. It adds **Performance Overview** and **Recent Performance Trend** before Recent rehearsal. The new outlined View Detailed Progress action uses Home's existing `onViewProgress` callback and selects the existing Progress tab; it does not duplicate Progress or its charts.

### Measurement and eligibility rules

`HomePerformanceOverview.fromHistory` uses the active UID and existing `TopicAttemptTracking.groupSessions`, `TopicAttemptGroup.completedAttempts`, and `TopicScoreTrends` projection. It chooses the latest genuinely completed, stored student report across topics, with chronological date/ID ordering consistent with existing attempt numbering. Incomplete, demo, prototype, unsaved/temporary and other-user records cannot supply the new overview's scores. The latest report does not have to be score-eligible: if a component or overall score is unavailable, it remains unavailable. An earlier valid score is not substituted for an unscored latest report.

The five values are the existing analytics scores for that exact attempt. They are displayed out of 100 with two decimal places, without changing the underlying measurements, formula precision, eligibility or scoring weights. The ring and progress bars use the corresponding score divided by 100 for geometry only. A genuine zero is represented as zero; no ring/bar is drawn for an unavailable score. No new individual scores, overall scores, ranking formulas or measurement categories are computed.

The line chart filters the latest saved report's normalized topic and speech type through the existing eligible overall-score series, discards unavailable points, and takes the last five eligible observations in chronological order. It preserves original attempt numbers, uses a fixed 0–100 vertical axis, and has explicit zero-point and one-point states. The horizontal spacing represents eligible attempt sequence, not elapsed calendar time. Connecting the observed points does not supply data for any skipped attempt. Numerical labels and screen-reader descriptions expose the same real scores independently of the plot. The chart is a lightweight local painter, not a new dependency or network service.

### Design and dark-mode scope

Home follows the existing brand palette, card shapes, text styles and responsive page frame. The new panels wrap labels and score values on smaller displays, including enlarged text. No logo artwork or icon was changed; Home uses the existing light wordmark variant on dark surfaces. A Home-scoped dark theme follows the device's dark setting (or an inherited dark theme) and adapts the active Home navigation bar. Shared widgets used by Home have dark-aware foregrounds without changing their light colors. The rest of the application retains its existing light design: this is not an application-wide dark-mode redesign or a persistent new theme preference.

The earlier uncommitted login/registration enhancements are preserved. The phase does not update authentication or password policy, MediaPipe/Whisper, report formulas, ranking/tie-breaking, analytics services, Hive field declarations or historical records. Build information identifies the new debug build as Phase 6D.1.

## Phase-specific files

- `lib/services/home_performance_overview.dart`: read-only projection from existing topic analytics.
- `lib/widgets/home_performance_overview_panel.dart`: circular score, component bars, recent line chart and empty/baseline states.
- `lib/screens/home_screen.dart`: panel placement, theme scope and existing navigation integration.
- `lib/screens/main_shell.dart`: Home-specific background, navigation and system-bar appearance in dark mode.
- `lib/core/app_theme.dart`, `lib/widgets/common_widgets.dart`, `lib/widgets/saved_rehearsal_tile.dart`: dark-aware Home colors; light appearance retained.
- `test/home_performance_overview_test.dart`: data isolation, same-topic selection, eligibility, chronology, zero vs null, five-point cap, unavailable latest results, baseline, persisted data, detailed-progress navigation, narrow-screen and dark-theme tests.
- `android/app/build.gradle.kts`: phase label only.
- This report.

## Android retesting

Use the configured private debug APK or run `flutter run --dart-define-from-file=.env.json`. Verify a newly registered account with no reports, one eligible attempt, multiple attempts with mixed scores and missing measurements, and attempts of unrelated topics/speech types. Compare Home's numbers with the corresponding saved reports. Confirm the trend contains at most five eligible observations and the latest report's unavailable overall score is not replaced with an older one. Switch accounts and verify no prior-user data appears. Test View Detailed Progress, Start Practice, View all and the recent-report link. Change the phone's light/dark setting, screen orientation and text scaling; check Home and its navigation for readability and overflow. The existing other tabs should continue to use their original design.

Automated widget and storage tests do not establish physical-device rendering or measurement accuracy. No real cloud transcription, Firebase account operation or device test is required for this read-only dashboard change.

## Verification — 24 December 2026

| Check | Observed result |
| --- | --- |
| Dart formatting (eight modified/new Dart files) | Passed; no further changes needed |
| `flutter analyze --no-pub` | Passed; no issues found (6.7 seconds) |
| Focused Home overview regression tests | Passed; seven tests |
| `flutter test --no-pub --reporter expanded` | Passed; 885 tests, no failures (1 minute 24 seconds) |
| `flutter build apk --debug --no-pub --dart-define-from-file=.env.json` | Passed; configured private Android debug APK generated |
| `git diff --check` | Passed |
| Physical Android testing | Not performed; use the checklist above |

APK: `build/app/outputs/flutter-apk/app-debug.apk` (246,627,838 bytes; built at 01:19 local time). The private configuration and compiled APK are not intended for public distribution. No credentials are included in this report. No commit or push was made. Phase 6D.1 is implemented and automated verification passed; physical-device acceptance remains pending.
