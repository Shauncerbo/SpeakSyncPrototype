import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/screens/main_shell.dart';
import 'package:speaksync_prototype/services/home_performance_overview.dart';
import 'package:speaksync_prototype/services/topic_score_trends.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';
import 'package:speaksync_prototype/widgets/home_performance_overview_panel.dart';

import 'phase_4d1_overall_scoring_test.dart' as fixture;
import 'phase_4d2_ranking_test.dart' as ranking;

void main() {
  testWidgets(
    'Home chips and plot inspect only eligible attempts and flag skipped attempts',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final overview = HomePerformanceOverview.fromHistory([
        ranking.measured('last', 90, 3),
        fixture.makeSession(
          id: 'no-overall',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          dateTime: DateTime(2026, 1, 2),
          storeOverall: false,
        ),
        ranking.measured('first', 81.25, 1),
      ], userId: 'uid-a');
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.8)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: HomePerformanceOverviewPanel(
                overview: overview,
                onViewProgress: () {},
              ),
            ),
          ),
        ),
      );
      final chart = find.byKey(const Key('home_trend_chart'));
      final first = find.byKey(const ValueKey('home_trend_attempt_1'));
      final last = find.byKey(const ValueKey('home_trend_attempt_3'));
      final selected = find.byKey(const Key('home_selected_attempt'));
      String? selectedText() => tester.widget<Text>(selected).data;
      expect(first, findsOneWidget);
      expect(last, findsOneWidget);
      expect(find.byKey(const ValueKey('home_trend_attempt_2')), findsNothing);
      expect(find.byKey(const Key('home_skipped_attempts')), findsOneWidget);
      expect(selectedText(), contains('Attempt 3 · January 3, 2026'));
      expect(selectedText(), contains('90.00 / 100'));
      final canvas = TestRecordingCanvas();
      tester
          .widget<CustomPaint>(chart)
          .painter!
          .paint(canvas, tester.getSize(chart));
      final segments = canvas.invocations.where(
        (call) =>
            call.invocation.memberName == #drawLine &&
            (call.invocation.positionalArguments[2] as Paint).strokeWidth ==
                2.5,
      );
      expect(segments.length, greaterThan(1));
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(selectedText(), contains('Attempt 1 · January 1, 2026'));
      expect(selectedText(), contains('81.25 / 100'));
      expect(tester.getSize(first).height, greaterThanOrEqualTo(48));
      expect(
        tester
            .getSemantics(
              find.bySemanticsLabel(
                RegExp('Attempt 1, January 1, 2026, 81.25 out of 100'),
              ),
            )
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopRight(chart) + const Offset(-10, 30));
      await tester.pumpAndSettle();
      expect(selectedText(), contains('90.00 / 100'));
      expect(overview.recentOverallPoints.map((p) => p.attemptNumber), [1, 3]);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'latest saved report and five eligible topic points use original chronology',
    () {
      final latestUnscored = fixture.makeSession(
        id: 'latest-unscored',
        ownerUserId: 'uid-a',
        isStoredRehearsal: true,
        dateTime: DateTime(2026, 1, 10),
        title: ' public speaking! ',
        monitorCamera: false,
      );
      final overview = HomePerformanceOverview.fromHistory([
        for (var i = 7; i >= 1; i--) ranking.measured('a$i', 75.0 + i, i),
        fixture.makeSession(
          id: 'missing',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          dateTime: DateTime(2026, 1, 8),
          storeOverall: false,
        ),
        ranking.measured('other-title', 94, 9, title: 'Different Topic'),
        ranking.measured('other-type', 95, 9, speechType: 'Prepared'),
        ranking.measured('other-user', 95, 20, uid: 'uid-b'),
        ranking.measured('temporary', 95, 21, saved: false),
        fixture.makeSession(
          id: 'prototype',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          prototype: true,
          dateTime: DateTime(2026, 1, 22),
        ),
        fixture.makeSession(
          id: 'incomplete',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          isIncompleteRehearsal: true,
          dateTime: DateTime(2026, 1, 23),
        ),
        latestUnscored,
      ], userId: 'uid-a');

      expect(overview.latest?.id, 'latest-unscored');
      expect(overview.attemptNumber, 9);
      expect(overview.scoreFor(TopicScoreMetric.overall), isNull);
      expect(overview.scoreFor(TopicScoreMetric.pace), 100);
      expect(overview.scoreFor(TopicScoreMetric.camera), isNull);
      expect(overview.recentOverallPoints.map((point) => point.attemptNumber), [
        3,
        4,
        5,
        6,
        7,
      ]);
      expect(overview.recentOverallPoints.map((point) => point.score), [
        78,
        79,
        80,
        81,
        82,
      ]);
    },
  );

  test(
    'unknown speech capture, zero component and unavailable scores stay distinct',
    () {
      final partial = fixture.makeSession(
        id: 'partial',
        ownerUserId: 'uid-a',
        isStoredRehearsal: true,
        speechAudioIncomplete: null,
        goodUs: 0,
        monitorCamera: false,
      );
      final overview = HomePerformanceOverview.fromHistory([
        partial,
      ], userId: 'uid-a');
      expect(overview.scoreFor(TopicScoreMetric.pace), isNull);
      expect(overview.scoreFor(TopicScoreMetric.fillers), isNull);
      expect(overview.scoreFor(TopicScoreMetric.posture), 0);
      expect(overview.scoreFor(TopicScoreMetric.camera), isNull);
      expect(overview.scoreFor(TopicScoreMetric.overall), isNull);
      expect(overview.recentOverallPoints, isEmpty);
    },
  );

  test('no authenticated saved student reports gives no performance data', () {
    final real = ranking.measured('real', 90, 1);
    final temporary = ranking.measured('temporary', 95, 2, saved: false);
    final demo = ranking.measured('initial-demo', 95, 3, uid: 'demo-user');
    for (final (history, uid) in [
      ([real], null),
      ([real], 'uid-b'),
      ([temporary], 'uid-a'),
      ([demo], 'demo-user'),
    ]) {
      final overview = HomePerformanceOverview.fromHistory(
        history,
        userId: uid,
      );
      expect(overview.latest, isNull);
      expect(overview.recentOverallPoints, isEmpty);
    }
  });

  testWidgets(
    'single eligible point and unavailable components have honest UI states',
    (tester) async {
      final scored = ranking.measured('first', 90, 1);
      final partial = fixture.makeSession(
        id: 'partial',
        ownerUserId: 'uid-a',
        isStoredRehearsal: true,
        dateTime: DateTime(2026, 1, 2),
        goodUs: 0,
        monitorCamera: false,
      );
      final overview = HomePerformanceOverview.fromHistory([
        scored,
        partial,
      ], userId: 'uid-a');
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomePerformanceOverviewPanel(
                overview: overview,
                onViewProgress: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('home_overall_ring')), findsNothing);
      expect(find.byKey(const Key('home_overall_unavailable')), findsOneWidget);
      final posture = find.byKey(const ValueKey('home_component_bar_posture'));
      expect(tester.widget<LinearProgressIndicator>(posture).value, 0);
      expect(
        find.byKey(const ValueKey('home_component_bar_camera')),
        findsNothing,
      );
      expect(
        find.textContaining('One eligible score is available'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('home_trend_attempt_1')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('home_trend_attempt_2')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'persisted scores populate Home and detailed progress uses existing tab',
    (tester) async {
      late Directory directory;
      late AppState state;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('home-overview-');
        final repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        state = AppState(repository: repository, useDemoData: false);
        await state.initialize();
        await state.activateAuthenticatedUser(
          userId: 'uid-a',
          email: 'student@example.test',
        );
        await state.markFirstLoginTutorialCompleted();
        for (final report in [
          ranking.measured('first', 85, 1, saved: false),
          ranking.measured(
            'different',
            95,
            2,
            title: 'Different topic',
            saved: false,
          ),
          ranking.measured('last', 95, 3, saved: false),
        ]) {
          state.setCurrentReport(report);
          expect(await state.saveCurrentReport(), isTrue);
        }
      });
      try {
        await tester.pumpWidget(
          AppStateScope(
            notifier: state,
            child: MaterialApp(theme: buildAppTheme(), home: const MainShell()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Performance Overview'), findsOneWidget);
        expect(find.text('Recent Performance Trend'), findsOneWidget);
        final ring = find.byKey(const Key('home_overall_ring'));
        expect(tester.widget<CircularProgressIndicator>(ring).value, .95);
        for (final (metric, value) in [
          ('pace', 1.0),
          ('fillers', .85),
          ('posture', .98),
          ('camera', 1.0),
        ]) {
          expect(
            tester
                .widget<LinearProgressIndicator>(
                  find.byKey(ValueKey('home_component_bar_$metric')),
                )
                .value,
            closeTo(value, 1e-9),
          );
        }
        expect(
          find.byKey(const ValueKey('home_trend_attempt_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('home_trend_attempt_2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('home_trend_attempt_3')),
          findsNothing,
        );
        final action = find.byKey(const Key('home_view_detailed_progress'));
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          MainShell.progressIndex,
        );
        expect(find.text('Your progress'), findsOneWidget);
        final selector = find.byKey(const Key('progress_topic_selector'));
        String? selected() =>
            tester.widget<DropdownButton<String>>(selector).value;
        expect(selected(), 'impromptu::public speaking');
        await tester.ensureVisible(selector);
        await tester.pumpAndSettle();
        await tester.tap(selector);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Different topic · Impromptu').last);
        await tester.pumpAndSettle();
        expect(selected(), 'impromptu::different topic');
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        expect(selected(), 'impromptu::different topic');
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(selected(), 'impromptu::public speaking');
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await state.activateAuthenticatedUser(
            userId: 'uid-b',
            email: 'other@example.test',
          );
          await state.markFirstLoginTutorialCompleted();
        });
        await tester.pumpAndSettle();
        expect(ring, findsNothing);
        expect(
          find.byKey(const ValueKey('home_trend_attempt_1')),
          findsNothing,
        );
        expect(find.text('No saved performance scores yet'), findsOneWidget);
        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        expect(selector, findsNothing);
        expect(find.text('No practiced topics yet'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        await tester.runAsync(() async {
          await Hive.close();
          await directory.delete(recursive: true);
        });
      }
    },
  );

  testWidgets(
    'five-point chart fits a narrow light layout with enlarged text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final overview = HomePerformanceOverview.fromHistory([
        for (var i = 1; i <= 5; i++) ranking.measured('a$i', 80.0 + i, i),
      ], userId: 'uid-a');
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: HomePerformanceOverviewPanel(
                  overview: overview,
                  onViewProgress: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final chart = find.byKey(const Key('home_trend_chart'));
      await tester.ensureVisible(chart);
      expect(chart, findsOneWidget);
      for (var i = 1; i <= 5; i++) {
        expect(find.byKey(ValueKey('home_trend_attempt_$i')), findsOneWidget);
      }
      final card = tester.widget<Card>(
        find.byKey(const Key('home_performance_overview')),
      );
      final context = tester.element(find.byWidget(card));
      expect(Theme.of(context).brightness, Brightness.light);
      expect(navy.computeLuminance(), lessThan(.1));
      expect(
        Theme.of(context).cardTheme.color!.computeLuminance(),
        greaterThan(.9),
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final deviceBrightness in Brightness.values) {
    testWidgets(
      'all tabs remain light under $deviceBrightness Android settings',
      (tester) async {
        tester.binding.platformDispatcher.platformBrightnessTestValue =
            deviceBrightness;
        addTearDown(
          tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
        );
        await tester.pumpWidget(
          AppStateScope(
            notifier: AppState(useDemoData: false),
            child: MaterialApp(theme: buildAppTheme(), home: const MainShell()),
          ),
        );
        final card = find.byKey(const Key('home_performance_overview'));
        expect(Theme.of(tester.element(card)).brightness, Brightness.light);
        expect(
          Theme.of(tester.element(find.byType(NavigationBar))).brightness,
          Brightness.light,
        );
        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.text('Your progress'))).brightness,
          Brightness.light,
        );
        expect(
          Theme.of(tester.element(find.byType(NavigationBar))).brightness,
          Brightness.light,
        );
        await tester.tap(find.text('Rehearsals'));
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(NavigationBar))).brightness,
          Brightness.light,
        );
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(NavigationBar))).brightness,
          Brightness.light,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
