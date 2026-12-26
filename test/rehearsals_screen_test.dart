import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/screens/main_shell.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/widgets/saved_rehearsal_tile.dart';

import 'phase_4d1_overall_scoring_test.dart' as fixture;

void main() {
  testWidgets(
    'topic groups and all attempts use the same account-scoped records',
    (tester) async {
      final state = AppState(useDemoData: false);
      await state.activateAuthenticatedUser(
        userId: 'library-user',
        email: 'library@example.test',
      );
      state.clearStorageError();
      for (final item in [
        (
          id: 'first',
          title: 'Public Speaking!',
          type: 'Impromptu',
          date: DateTime(2026, 1, 1),
        ),
        (
          id: 'second',
          title: ' public   speaking ',
          type: 'Impromptu',
          date: DateTime(2026, 1, 2),
        ),
        (
          id: 'third',
          title: 'Public Speaking',
          type: 'Prepared',
          date: DateTime(2026, 1, 3),
        ),
      ]) {
        state.setCurrentReport(
          fixture.makeSession(
            id: item.id,
            ownerUserId: 'library-user',
            title: item.title,
            speechType: item.type,
            dateTime: item.date,
          ),
        );
        await state.saveCurrentReport();
      }
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const MainShell(initialIndex: MainShell.rehearsalsIndex),
          ),
        ),
      );
      expect(find.text('2 topics'), findsOneWidget);
      expect(find.text('Impromptu · 2 attempts'), findsOneWidget);
      expect(find.text('Prepared · 1 attempt'), findsOneWidget);
      expect(find.textContaining('Best Attempt'), findsNothing);

      for (final segment in ['All Attempts', 'By Topic']) {
        await tester.tap(find.text(segment));
        await tester.pump(const Duration(milliseconds: 25));
      }
      await tester.tap(find.text('All Attempts'));
      await tester.pumpAndSettle();
      expect(find.text('3 attempts'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Public Speaking!'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Impromptu · Attempt 1'), findsOneWidget);
      expect(find.text('Impromptu · Attempt 2'), findsOneWidget);
      await tester.ensureVisible(find.text('Public Speaking!'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Public Speaking!'));
      await tester.pumpAndSettle();
      expect(find.byType(SessionDetailsScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('By Topic'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('By Topic'));
      await tester.pumpAndSettle();
      final topic = find.byKey(
        ValueKey(TopicAttemptTracking.topicKey('Public Speaking', 'Impromptu')),
      );
      await tester.ensureVisible(topic);
      await tester.pumpAndSettle();
      await tester.tap(topic);
      await tester.pumpAndSettle();
      expect(find.byType(TopicAttemptsScreen), findsOneWidget);
      expect(find.text('Attempt Ranking'), findsOneWidget);
      expect(
        find.text(
          'Ranking requires at least two eligible attempts with valid Overall Performance Scores.',
        ),
        findsOneWidget,
      );
      expect(find.text('Best Attempt'), findsNothing);
      expect(find.byKey(const Key('ranked_attempt_first')), findsNothing);
      expect(find.text('Attempt 1'), findsOneWidget);
      expect(find.text('Attempt 2'), findsOneWidget);
      expect(
        find.text('Ranking unavailable until valid scores are available.'),
        findsOneWidget,
      );
      expect(find.text('Performance score: 100.00'), findsWidgets);
      await tester.ensureVisible(find.byKey(const Key('practice_topic_again')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('practice_topic_again')));
      await tester.pumpAndSettle();
      expect(find.byType(PracticeSetupScreen), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('speech_title')))
            .controller!
            .text
            .trim(),
        'public   speaking',
      );
      expect(find.text('Impromptu'), findsOneWidget);
      expect(state.sessions, hasLength(3));
    },
  );

  testWidgets('small large-text library and both segments remain usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState();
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
          home: const MainShell(initialIndex: MainShell.rehearsalsIndex),
        ),
      ),
    );
    await tester.tap(find.text('All Attempts'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Climate Change Speech'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(SavedRehearsalTile), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('By Topic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('By Topic'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ranked topic details fit a small large-text screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(useDemoData: false);
    await state.activateAuthenticatedUser(
      userId: 'layout-user',
      email: 'layout@example.test',
    );
    // Controlled stored-record fixtures exercise the existing eligibility gate;
    // these are isolated test data, not actual student records.
    for (var i = 1; i <= 2; i++) {
      state.setCurrentReport(
        fixture.makeSession(
          id: 'layout-$i',
          ownerUserId: 'layout-user',
          isStoredRehearsal: true,
          dateTime: DateTime(2026, 1, i),
        ),
      );
      await state.saveCurrentReport();
    }
    final group = TopicAttemptTracking.groupSessions(
      state.topicHistory,
      userId: state.activeUserId,
    ).single;
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: TopicAttemptsScreen(group: group),
        ),
      ),
    );
    expect(find.text('Best Attempt: Attempt 2'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('topic_attempt_2')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
