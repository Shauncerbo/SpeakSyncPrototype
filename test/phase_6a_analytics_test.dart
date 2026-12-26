import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/services/rehearsal_activity.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/services/topic_score_trends.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/widgets/topic_progress_analytics.dart';

import 'phase_4d1_overall_scoring_test.dart' show makeSession;

const _uid = 'uid-a';

// The manuscript example is represented by synthetic, internally consistent
// measurement evidence only in tests. No records are inserted into app data.
PracticeSession _example(
  String id,
  int day, {
  required int words,
  required int fillers,
  required int posture,
  required int camera,
  bool overall = true,
  bool monitorCamera = true,
  bool incomplete = false,
}) => makeSession(
  id: id,
  ownerUserId: _uid,
  isStoredRehearsal: true,
  isIncompleteRehearsal: incomplete,
  dateTime: DateTime(2026, 1, day),
  transcript: [
    ...List.filled(fillers, 'kuan'),
    ...List.filled(words - fillers, 'speech'),
  ].join(' '),
  goodUs: posture * 500000,
  poseUs: 50000000,
  facingUs: camera * 600000,
  faceUs: 60000000,
  storeOverall: overall,
  monitorCamera: monitorCamera,
);

PracticeSession _first({int day = 1, bool overall = true}) => _example(
  'fixture-1',
  day,
  words: 98,
  fillers: 8,
  posture: 60,
  camera: 55,
  overall: overall,
);
PracticeSession _second({int day = 2}) =>
    _example('fixture-2', day, words: 112, fillers: 5, posture: 80, camera: 70);
PracticeSession _third({int day = 3, bool overall = true}) => _example(
  'fixture-3',
  day,
  words: 140,
  fillers: 2,
  posture: 95,
  camera: 85,
  overall: overall,
);

TopicAttemptGroup _group(Iterable<PracticeSession> items) =>
    TopicAttemptTracking.groupSessions(items, userId: _uid).single;

Future<void> _render(WidgetTester tester, TopicAttemptGroup group) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(1.5), disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: TopicProgressAnalytics(group: group),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Descriptive rehearsal activity', () {
    final now = DateTime(2026, 1, 20, 12);
    test('no records means zero counts but unavailable average', () {
      final activity = RehearsalActivity([], userId: _uid, now: now);
      expect(activity.completedCount, 0);
      expect(activity.totalDuration, Duration.zero);
      expect(activity.averageDuration, isNull);
      expect(activity.lastSevenDays, 0);
      expect(activity.countsBySpeechType.values, everyElement(0));
    });

    test(
      'only deduplicated owned genuine completed saved records contribute',
      () {
        final a = makeSession(
          id: 'a',
          ownerUserId: _uid,
          isStoredRehearsal: true,
          speechType: 'Prepared',
          duration: const Duration(seconds: 60),
          dateTime: now.subtract(const Duration(days: 7)),
          storeOverall: false,
        );
        final b = makeSession(
          id: 'b',
          ownerUserId: _uid,
          isStoredRehearsal: true,
          speechType: 'Persuasive',
          duration: const Duration(seconds: 90),
          dateTime: now.subtract(const Duration(days: 8)),
          speechAudioIncomplete: null,
        );
        final c = makeSession(
          id: 'c',
          ownerUserId: _uid,
          isStoredRehearsal: true,
          speechType: 'Impromptu',
          duration: const Duration(seconds: 120),
          dateTime: now,
        );
        final activity = RehearsalActivity(
          [
            a,
            a,
            b,
            c,
            makeSession(
              id: 'foreign',
              ownerUserId: 'uid-b',
              isStoredRehearsal: true,
            ),
            makeSession(
              id: 'initial-example',
              ownerUserId: _uid,
              isStoredRehearsal: true,
            ),
            makeSession(
              id: 'prototype',
              ownerUserId: _uid,
              isStoredRehearsal: true,
              prototype: true,
            ),
            makeSession(
              id: 'unfinished',
              ownerUserId: _uid,
              isStoredRehearsal: true,
              isIncompleteRehearsal: true,
            ),
            makeSession(id: 'temporary', ownerUserId: _uid),
          ],
          userId: _uid,
          now: now,
        );
        expect(activity.completedCount, 3);
        expect(activity.totalDuration, const Duration(seconds: 270));
        expect(activity.averageDuration, const Duration(seconds: 90));
        expect(activity.lastSevenDays, 2);
        expect(activity.countsBySpeechType, {
          'Prepared': 1,
          'Persuasive': 1,
          'Impromptu': 1,
        });
        expect(activity.otherCount, 0);
        expect(
          RehearsalActivity(
            [a, b, c],
            userId: 'uid-b',
            now: now,
          ).completedCount,
          0,
        );
      },
    );

    test(
      'invalid duration does not reduce time totals or invent an average',
      () {
        final zero = makeSession(
          id: 'zero-time',
          ownerUserId: _uid,
          isStoredRehearsal: true,
          duration: Duration.zero,
          dateTime: now,
        );
        final future = makeSession(
          id: 'future',
          ownerUserId: _uid,
          isStoredRehearsal: true,
          dateTime: now.add(const Duration(seconds: 1)),
        );
        final activity = RehearsalActivity(
          [zero, future],
          userId: _uid,
          now: now,
        );
        expect(activity.completedCount, 2);
        expect(activity.durationCount, 1);
        expect(activity.averageDuration, future.duration);
        expect(activity.lastSevenDays, 1);
        expect(
          RehearsalActivity([zero], userId: _uid, now: now).averageDuration,
          isNull,
        );
      },
    );
  });

  group('Score changes and ranking', () {
    test(
      'supplied three-attempt example matches all component scores, ranks and contributions',
      () {
        final attempts = [_first(), _second(), _third()];
        final group = _group(attempts.reversed);
        final trends = TopicScoreTrends(group);
        const expected = {
          TopicScoreMetric.pace: [70.0, 80.0, 100.0],
          TopicScoreMetric.fillers: [60.0, 75.0, 90.0],
          TopicScoreMetric.posture: [60.0, 80.0, 95.0],
          TopicScoreMetric.camera: [55.0, 70.0, 85.0],
          TopicScoreMetric.overall: [61.5, 76.5, 92.75],
        };
        for (final entry in expected.entries) {
          final points = trends.points(entry.key);
          for (var i = 0; i < points.length; i++) {
            expect(points[i].score, closeTo(entry.value[i], 1e-9));
          }
        }
        expect(group.rankedAttempts.map((attempt) => attempt.id), [
          'fixture-3',
          'fixture-2',
          'fixture-1',
        ]);
        expect(group.bestAttempt?.id, 'fixture-3');
        expect(
          attempts.map((attempt) => group.performanceRankFor(attempt.id)),
          [3, 2, 1],
        );
        final insights = trends.insights!;
        expect(insights.overallChange, closeTo(31.25, 1e-9));
        const expectedContributions = {
          TopicScoreMetric.pace: 7.5,
          TopicScoreMetric.fillers: 9.0,
          TopicScoreMetric.posture: 8.75,
          TopicScoreMetric.camera: 6.0,
        };
        for (final entry in expectedContributions.entries) {
          expect(insights.contributions[entry.key], closeTo(entry.value, 1e-9));
        }
        expect(
          insights.contributions.values.fold(0.0, (a, b) => a + b),
          closeTo(insights.overallChange, 1e-9),
        );
        expect(insights.largestPositive, [TopicScoreMetric.fillers]);
        expect(insights.declined, isEmpty);
      },
    );

    test(
      'decline, mixed contributions and equal scores are interpreted honestly',
      () {
        final declined = TopicScoreTrends(
          _group([_third(day: 1), _first(day: 2)]),
        ).insights!;
        expect(declined.overallChange, closeTo(-31.25, 1e-9));
        expect(declined.largestPositive, isEmpty);
        expect(declined.declined, hasLength(4));
        final mixed = _example(
          'mixed',
          2,
          words: 140,
          fillers: 10,
          posture: 80,
          camera: 85,
        );
        final mixedInsights = TopicScoreTrends(
          _group([_first(), mixed]),
        ).insights!;
        expect(mixedInsights.overallChange, greaterThan(0));
        expect(mixedInsights.declined, [TopicScoreMetric.fillers]);
        final same = _example(
          'same',
          2,
          words: 98,
          fillers: 8,
          posture: 60,
          camera: 55,
        );
        final tied = _group([_first(), same]);
        final equal = TopicScoreTrends(tied).insights!;
        expect(equal.overallChange, 0);
        expect(equal.contributions.values, everyElement(0));
        expect(equal.largestPositive, isEmpty);
        expect(equal.declined, isEmpty);
        expect(tied.bestAttempt!.id, 'same');
      },
    );

    test(
      'individual valid comparisons survive missing overall; incomplete record stays unranked',
      () {
        final group = _group([_first(overall: false), _third(overall: false)]);
        final result = TopicScoreTrends(group);
        expect(result.change(TopicScoreMetric.overall), isNull);
        expect(result.change(TopicScoreMetric.pace), closeTo(30, 1e-9));
        expect(result.insights, isNull);
        expect(group.savedDeliveryComparisons, hasLength(4));
        expect(
          group.savedDeliveryComparisons.every(
            (comparison) => comparison.trend == TopicMetricTrend.improved,
          ),
          isTrue,
        );
        final unfinished = _example(
          'unfinished',
          4,
          words: 140,
          fillers: 2,
          posture: 95,
          camera: 85,
          incomplete: true,
        );
        final withGap = _group([_first(), _third(), unfinished]);
        expect(withGap.completedAttempts, hasLength(2));
        expect(withGap.performanceRankFor(unfinished.id), isNull);
        expect(TopicScoreTrends(withGap).insights, isNull);
        expect(withGap.savedDeliveryComparisons, isEmpty);
      },
    );

    test(
      'older unknown-audio report cannot generate speech comparisons or overall insights',
      () {
        final legacy = makeSession(
          id: 'legacy',
          ownerUserId: _uid,
          isStoredRehearsal: true,
          dateTime: DateTime(2026, 1, 1),
          speechAudioIncomplete: null,
        );
        final group = _group([legacy, _third()]);
        expect(TopicScoreTrends(group).insights, isNull);
        expect(group.savedDeliveryComparisons.map((value) => value.label), [
          'Acceptable posture time',
          'Estimated camera-facing time',
        ]);
      },
    );
  });

  testWidgets(
    'single complete or partial score is a baseline, never self-compared',
    (tester) async {
      await _render(tester, _group([_first()]));
      expect(find.text('Performance Baseline'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('baseline_overall')))
            .data,
        '61.50 / 100',
      );
      expect(find.textContaining('Best Attempt'), findsNothing);
      expect(find.text('Performance Changes'), findsNothing);
      expect(find.text('Performance Insights'), findsNothing);
      expect(find.byKey(const ValueKey('baseline_pace')), findsOneWidget);
      expect(
        find.textContaining('Complete another rehearsal of this topic'),
        findsOneWidget,
      );
      final zero = _example(
        'zero-score',
        1,
        words: 140,
        fillers: 20,
        posture: 0,
        camera: 0,
        monitorCamera: false,
      );
      final incomplete = _example(
        'incomplete',
        2,
        words: 140,
        fillers: 2,
        posture: 95,
        camera: 85,
        incomplete: true,
      );
      // Keep the original attempt number even when another record is incomplete.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: TopicProgressAnalytics(group: _group([zero, incomplete])),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Performance Baseline'), findsOneWidget);
      expect(find.text('0.00 / 100'), findsNWidgets(2));
      expect(find.text('Score unavailable'), findsNWidgets(2));
      expect(find.text('Performance Changes'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'balanced selector and weighted insights remain readable on a small screen',
    (tester) async {
      await _render(tester, _group([_first(), _second(), _third()]));
      expect(find.text('Performance Changes'), findsOneWidget);
      expect(find.text('Performance Insights'), findsOneWidget);
      final posture = find.byKey(const ValueKey('progress_metric_posture'));
      final camera = find.byKey(const ValueKey('progress_metric_camera'));
      expect(
        tester.getCenter(posture).dy,
        closeTo(tester.getCenter(camera).dy, .01),
      );
      for (final (name, label) in [
        ('pace', '+7.50'),
        ('fillers', '+9.00'),
        ('posture', '+8.75'),
        ('camera', '+6.00'),
      ]) {
        expect(
          tester.widget<Text>(find.byKey(ValueKey('contribution_$name'))).data,
          label,
        );
      }
      await tester.ensureVisible(
        find.byKey(const Key('insight_overall_change')),
      );
      await tester.pumpAndSettle();
      expect(find.text('+31.25 points overall'), findsOneWidget);
      expect(
        find.text('Largest positive contribution: Filler.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'raw pace moves away from target even as WPM increases; metrics stay independent',
    () {
      final first = _example(
        'target',
        1,
        words: 170,
        fillers: 2,
        posture: 70,
        camera: 85,
        overall: false,
      );
      final latest = _example(
        'fast',
        2,
        words: 200,
        fillers: 8,
        posture: 80,
        camera: 85,
        overall: false,
      );
      final comparisons = _group([first, latest]).savedDeliveryComparisons;
      expect(comparisons.map((value) => value.trend), [
        TopicMetricTrend.declined,
        TopicMetricTrend.declined,
        TopicMetricTrend.improved,
        TopicMetricTrend.unchanged,
      ]);
      expect(comparisons.first.summary, contains('30 WPM farther'));
    },
  );

  testWidgets(
    'topic history shows one baseline and no rank for a single completed attempt',
    (tester) async {
      final state = AppState(useDemoData: false);
      await state.activateAuthenticatedUser(
        userId: _uid,
        email: 'student@example.test',
      );
      final first = _first();
      state.setCurrentReport(first);
      await state.saveCurrentReport();
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: TopicAttemptsScreen(group: _group([first])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Performance Baseline'), findsOneWidget);
      expect(find.text('Performance Changes'), findsNothing);
      expect(find.text('Attempt History'), findsOneWidget);
      expect(find.byKey(const Key('topic_attempt_1')), findsOneWidget);
      expect(find.text('61.50'), findsOneWidget);
      expect(find.textContaining('Rank #'), findsNothing);
      expect(find.textContaining('Best Attempt:'), findsNothing);
      expect(find.byKey(const Key('practice_topic_again')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an old single valid trend point stays visible across later gaps',
    (tester) async {
      final records = [
        _first(),
        for (var day = 2; day <= 9; day++)
          _example(
            'gap-$day',
            day,
            words: 140,
            fillers: 2,
            posture: 95,
            camera: 85,
            overall: false,
          ),
      ];
      await _render(tester, _group(records));
      expect(find.byKey(const ValueKey('trend_overall_1')), findsOneWidget);
      expect(find.textContaining('One score is available.'), findsOneWidget);
      expect(find.text('Insights unavailable'), findsOneWidget);
      expect(find.textContaining('Best Attempt:'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
