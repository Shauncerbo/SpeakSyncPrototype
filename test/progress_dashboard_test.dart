import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/models/practice_settings.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';
import 'package:speaksync_prototype/widgets/common_widgets.dart';

import 'phase_4d1_overall_scoring_test.dart' as fixture;
import 'phase_4d2_ranking_test.dart' as ranking;

void main() {
  testWidgets(
    'Progress uses saved per-topic scores and updates on account switch',
    (tester) async {
      late Directory directory;
      late AppState state;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp(
          'speaksync-progress-',
        );
        final repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        state = AppState(repository: repository, useDemoData: false);
        await state.initialize();
        await state.activateAuthenticatedUser(
          userId: 'uid-a',
          email: 'a@example.test',
        );
        for (final session in [
          ranking.measured('first', 85, 1, saved: false),
          ranking.measured('latest', 95, 2, saved: false),
          fixture.makeSession(
            id: 'other',
            ownerUserId: 'uid-a',
            title: 'Public Speaking',
            speechType: 'Persuasive',
            dateTime: DateTime.now().subtract(const Duration(minutes: 1)),
            monitorCamera: false,
          ),
        ]) {
          if (session.speechType == 'Persuasive') {
            state.setCurrentSetup(
              const PracticeSettings(
                speechTitle: 'Public Speaking',
                speechContent: 'Practise speaking with purpose.',
                speechType: 'Persuasive',
                languageMode: 'Mixed',
                selectedDuration: '1 minute',
                monitorBodyLanguage: true,
                monitorCameraAttention: false,
                monitorFillers: true,
                monitorPace: true,
                enableLiveFeedback: false,
              ),
            );
          }
          state.setCurrentReport(session);
          expect(await state.saveCurrentReport(), isTrue);
        }
      });
      try {
        await tester.pumpWidget(
          AppStateScope(
            notifier: state,
            child: MaterialApp(
              theme: buildAppTheme(),
              home: const Scaffold(body: ProgressScreen()),
            ),
          ),
        );
        expect(
          find.text('1 rehearsal'),
          findsOneWidget,
          reason: tester
              .widgetList<MetricCard>(find.byType(MetricCard))
              .map((card) => '${card.label}: ${card.value}')
              .join(', '),
        );
        expect(find.text('3 min'), findsOneWidget);
        expect(find.text('Performance Baseline'), findsOneWidget);
        expect(find.text('Combined Performance Trend'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('combined_score_overall')),
              )
              .data,
          'Unavailable',
        );
        expect(find.text('Performance Changes'), findsNothing);
        expect(find.text('Score unavailable'), findsWidgets);
        final isolate = find.byKey(const ValueKey('combined_only_pace'));
        final restore = find.byKey(const Key('combined_show_all'));
        await tester.ensureVisible(isolate);
        await tester.pumpAndSettle();
        await tester.tap(isolate);
        await tester.pumpAndSettle();
        expect(tester.widget<TextButton>(restore).onPressed, isNotNull);
        final selector = find.byKey(const Key('progress_topic_selector'));
        await tester.ensureVisible(selector);
        await tester.pumpAndSettle();
        await tester.tap(selector);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Public Speaking · Impromptu').last);
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextButton>(restore).onPressed,
          isNull,
          reason: 'A different speech type must start with all five lines',
        );
        expect(find.text('Best Attempt: Attempt 2'), findsOneWidget);
        expect(
          find.textContaining('95.00 / 100 Overall Performance Score'),
          findsOneWidget,
        );
        expect(find.text('+10.00 pts · Improved'), findsOneWidget);
        expect(find.text('Performance Insights'), findsOneWidget);
        expect(find.text('Combined Performance Trend'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('combined_score_overall')),
              )
              .data,
          '95.00 / 100',
        );
        final combinedPlot = find.byKey(const Key('combined_plot'));
        await tester.ensureVisible(combinedPlot);
        await tester.pumpAndSettle();
        await tester.tapAt(
          tester.getTopLeft(combinedPlot) +
              Offset(tester.getSize(combinedPlot).width / 4, 30),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('combined_score_overall')),
              )
              .data,
          '85.00 / 100',
        );
        expect(find.byKey(const ValueKey('trend_overall_1')), findsOneWidget);
        expect(find.byKey(const ValueKey('trend_overall_2')), findsOneWidget);
        expect(find.text('Session history'), findsNothing);
        final pace = find.byKey(const ValueKey('progress_metric_pace'));
        await tester.ensureVisible(pace);
        await tester.pumpAndSettle();
        for (final metric in ['pace', 'overall', 'pace', 'overall']) {
          await tester.tap(find.byKey(ValueKey('progress_metric_$metric')));
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.tap(pace);
        await tester.pumpAndSettle();
        expect(find.text('Best Attempt: Attempt 2'), findsOneWidget);
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('combined_score_overall')),
              )
              .data,
          '85.00 / 100',
        );
        expect(find.byKey(const ValueKey('trend_pace_1')), findsOneWidget);
        expect(find.byKey(const ValueKey('trend_overall_1')), findsNothing);
        await tester.runAsync(
          () async => state.activateAuthenticatedUser(
            userId: 'uid-b',
            email: 'b@example.test',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No practiced topics yet'), findsOneWidget);
        expect(find.textContaining('Best Attempt:'), findsNothing);
        expect(find.byKey(const ValueKey('trend_pace_1')), findsNothing);
        expect(find.byKey(const Key('combined_empty')), findsOneWidget);
        expect(restore, findsNothing);
        expect(
          find.byKey(const Key('combined_selected_attempt')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('combined_score_overall')),
          findsNothing,
        );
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

  testWidgets('small large-text progress charts and comparison gaps fit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    addTearDown(
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
    );
    final state = AppState(useDemoData: false);
    await state.activateAuthenticatedUser(
      userId: 'uid-a',
      email: 'a@example.test',
    );
    for (final session in [
      ranking.measured('first', 85, 1),
      fixture.makeSession(
        id: 'second',
        ownerUserId: 'uid-a',
        isStoredRehearsal: true,
        dateTime: DateTime(2026, 1, 2),
        monitorCamera: false,
      ),
    ]) {
      state.setCurrentReport(session);
      await state.saveCurrentReport();
    }
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: const Scaffold(body: ProgressScreen()),
        ),
      ),
    );
    expect(find.text('Ranking unavailable'), findsOneWidget);
    expect(find.textContaining('One score is available.'), findsOneWidget);
    expect(find.text('Comparison unavailable'), findsWidgets);
    expect(find.textContaining('Best Attempt:'), findsNothing);
    final plot = find.byKey(const Key('combined_plot'));
    expect(Theme.of(tester.element(plot)).brightness, Brightness.light);
    await tester.ensureVisible(plot);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('trend_overall_2')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
