# Phase 6D.2 — Combined Performance Trend

## Implementation

The existing Progress dashboard retains its Practice activity, speech-type distribution, topic selector, individual performance charts, Performance Changes, delivery comparisons, Performance Insights, and Best Attempt information. The existing topic-ranked history remains in Rehearsals. The original `Performance trends` heading now reads `Topic Performance Trends`. A new **Combined Performance Trend** card follows the individual chart and precedes Performance Changes. It also appears for one completed attempt (after the baseline) and for empty/ineligible data.

### Data and score integrity

`ProgressScreen` continues to select the authenticated UID's topic group through `TopicAttemptTracking.groupSessions`, which normalizes titles and speech types, removes duplicate session IDs, and sorts by date then ID. `TopicProgressAnalytics` passes its existing `TopicScoreTrends` instance into the new `CombinedPerformanceTrend` widget. The combined graph does not calculate any component or overall score. The five series use the same stored-score verification, recording-completeness rules, and ranking eligibility as the existing individual charts and Phase 6D.1 Home overview.

The x-axis is chronological attempt number (not rank or elapsed calendar time). The vertical axis is fixed from 0 to 100. Every unavailable score stays null: line segments stop at an unavailable observation and restart only at consecutive valid observations. A measured zero remains a genuine plotted point. Incomplete, prototype, unsaved, legacy-ineligible, or otherwise unavailable scores do not gain synthetic values. Duplicate or other-user scores do not enter the series. A single available attempt is rendered as points without an invented trend.

To keep the mobile chart readable, the initial window shows the most recent six chronological attempts (or fewer). Older/newer controls allow browsing every attempt, preserving unavailable gaps and original attempt numbers. Windows do not manufacture intermediate values; the line does not extend beyond its displayed window. Selecting a topic/account creates a new analytics widget keyed by UID and topic, resetting the graph's selection.

Tap an attempt's column in the graph or use the **Inspect an attempt** selector to view the selected attempt's date and all five exact saved scores, shown to two decimal places, or Unavailable. The latest visible attempt is selected initially. The selector and ordinary text also provide a non-gesture, non-color-dependent alternative to reading the plot.

### Visual design and accessibility

The graph uses the existing card shape/typography, fixed-axis grid, distinct colored lines and marker shapes. The Overall line has a thicker stroke and ring markers; the four component lines use circle, square, triangle and diamond markers. Equal scores can overlap, so the exact-value list remains the definitive way to distinguish identical points. Responsive wrapping, bounded windows and a theme-aware palette support narrow screens, enlarged text, and landscape. No new chart dependency, animation, network request, logo or asset change was introduced.

The Phase 6D.1 Home dark palette now applies to Progress and its active navigation bar as well. Practice activity, the topic selector, individual charts, comparison cards, baseline, and insights use dark-aware colors; their light appearance and data are retained. Other tabs and routes retain the existing theme. This is not an application-wide dark-mode redesign.

The seven equations, weights, thresholds, ranking policy, Hive adapters/models, existing records, authentication flow, speech processing and MediaPipe reliability code were not modified. Pending earlier login/registration changes and Phase 6D.1 changes remain in the worktree. The Android build label identifies Phase 6D.2.

## Phase-specific files

- `lib/widgets/combined_performance_trend.dart`: new chart, marker legend, gap-safe painter, chronological paging, exact-score inspection, baseline and empty states.
- `lib/widgets/topic_progress_analytics.dart`: integration with the existing trend projection; dark-aware existing analytics.
- `lib/screens/progress_screens.dart`: Progress dark theme scope and empty-topic graph.
- `lib/widgets/rehearsal_activity_panel.dart`: dark-aware activity and distribution display.
- `lib/core/app_theme.dart`, `lib/screens/home_screen.dart`, `lib/screens/main_shell.dart`: shared dashboard theme and navigation; Home overview preserved.
- `android/app/build.gradle.kts`: build phase label only.
- `test/combined_performance_trend_test.dart`: six new chart tests for actual line painting, five colors/stroke widths, selection, missing-data gaps, true zero, empty/single attempts, chronological paging and responsive dark layout.
- `test/progress_dashboard_test.dart`: topic selection, exact values from persisted records, account isolation and populated dark-dashboard layout.
- `test/home_performance_overview_test.dart`: Phase 6D.1 regression coverage and shared Home/Progress dark appearance.
- `test/phase_6a_analytics_test.dart`: baseline-score assertion scoped to the original baseline widget now that the same eligible score also appears in the combined graph.
- This report.

## Physical Android acceptance checklist

1. Open Home and verify the latest scores and five-point topic trend are unchanged. Tap View Detailed Progress.
2. Select a topic under Progress. Verify the existing individual charts and new five-series chart against its saved attempt reports. Select different speech types with the same title and verify separate graphs.
3. Tap a graph column and use Inspect an attempt; verify all five values, date, original attempt number, and any unavailable entries.
4. Test a new account, a single saved attempt, a topic with ineligible results, a genuine zero score, and a missing measurement between two valid attempts. Verify no artificial values or lines across missing measurements.
5. Use a topic with more than six attempts and browse both directions. Check the oldest and newest windows and the selected attempt.
6. Switch between authenticated accounts and verify previous data/selection cannot leak.
7. Check portrait, landscape, enlarged system text, dark/light device settings, and TalkBack. Confirm Home and Progress remain readable, the original logo is unchanged, and Rehearsals and Settings retain their existing appearance.
8. Confirm individual charts, Practice activity, speech-type distribution, Performance Changes, Performance Insights, Best Attempt, and Rehearsals ranking still use existing saved data and rules.

No cloud inference, real account operation, or physical-device measurement is needed to exercise the read-only graph. Widget tests do not demonstrate device-specific rendering, TalkBack behavior, or real measurement accuracy.

## Verification — 24 December 2026

| Check | Observed result |
| --- | --- |
| Dart formatting (11 phase-modified/new Dart files) | Passed; final run made no changes |
| `flutter analyze --no-pub` | Passed; no issues found (14.0 seconds) |
| `flutter test --no-pub --reporter expanded test/combined_performance_trend_test.dart` | Passed; all six new tests |
| `flutter test --no-pub --reporter expanded` | Passed; 891 tests, zero failures (1 minute 38 seconds), including Phase 6D.1 regression tests |
| `flutter build apk --debug --no-pub --dart-define-from-file=.env.json` | Passed; configured private DeepInfra Android debug APK generated (56.8 seconds Gradle task) |
| `git diff --check` | Passed |
| Physical Android acceptance tests | Not performed |

Initial focused chart tests exposed a test-matcher issue: the matcher expected the first painted line to be a performance series rather than the axis grid. The regression tests now inspect recorded canvas calls, normalize colors to ARGB, and independently check the number of plotted segments. No production scoring changes were needed. The final complete test suite passed.

APK: `build/app/outputs/flutter-apk/app-debug.apk` (246,647,463 bytes, built at 01:32 local time). The configuration was supplied privately without printing credentials. Both the local configuration and APK are ignored by Git. No commit or push was made. Phase 6D.2 implementation and automated verification are complete; physical-device acceptance remains pending.
