import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/screens/main_shell.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/widgets/saved_rehearsal_tile.dart';

import 'phase_4d1_overall_scoring_test.dart' as fixture;

Widget harness(
  AppState state, {
  Widget home = const MainShell(),
  bool reducedMotion = false,
}) => AppStateScope(
  notifier: state,
  child: MaterialApp(
    theme: buildAppTheme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
      child: child!,
    ),
    home: home,
  ),
);

void main() {
  testWidgets(
    'rapid tab changes keep the rehearsal segment and scroll position',
    (tester) async {
      tester.view.physicalSize = const Size(380, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness(AppState()));
      await tester.tap(find.text('Rehearsals'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Attempts'));
      await tester.pumpAndSettle();
      final list = find.byKey(const PageStorageKey('rehearsals_scroll'));
      final scroll = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scroll).position;
      position.jumpTo(80);
      await tester.pumpAndSettle();
      final before = position.pixels;
      expect(before, greaterThan(0));
      for (final tab in [
        'Settings',
        'Progress',
        'Home',
        'Progress',
        'Rehearsals',
      ]) {
        await tester.tap(find.text(tab));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(scroll).position.pixels, before);
      expect(find.byType(SavedRehearsalTile), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('four tabs, one practice action, no placeholder notification', (
    tester,
  ) async {
    final state = AppState(useDemoData: false);
    await tester.pumpWidget(harness(state, reducedMotion: true));
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.destinations.cast<NavigationDestination>().map((e) => e.label), [
      'Home',
      'Rehearsals',
      'Progress',
      'Settings',
    ]);
    expect(bar.animationDuration, Duration.zero);
    expect(find.text('Start Practice'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('No rehearsals yet'), findsOneWidget);
    expect(find.text('Coaching tip'), findsNothing);
    await tester.tap(find.text('Rehearsals'));
    await tester.pumpAndSettle();
    expect(find.text('Your rehearsals'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      MainShell.rehearsalsIndex,
    );
    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    expect(find.text('Your progress'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      MainShell.settingsIndex,
    );
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Start Practice'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home and rehearsal list use saved active-user reports and real provisional score',
    (tester) async {
      final state = AppState(useDemoData: false);
      await state.activateAuthenticatedUser(
        userId: 'student-a',
        email: 'a@example.test',
      );
      state.clearStorageError();
      final now = DateTime.now();
      final old = fixture.makeSession(
        id: 'older',
        ownerUserId: 'student-a',
        dateTime: now.subtract(const Duration(days: 15)),
        title: 'Older rehearsal',
        storeOverall: false,
      );
      final latest = fixture.makeSession(
        id: 'latest',
        ownerUserId: 'student-a',
        dateTime: now.subtract(const Duration(minutes: 2)),
        title: 'Latest rehearsal',
      );
      state.setCurrentReport(old);
      await state.saveCurrentReport();
      state.setCurrentReport(latest);
      await state.saveCurrentReport();
      await tester.pumpWidget(harness(state));
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('2 min'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Latest rehearsal'), findsOneWidget);
      expect(find.text('Coaching tip'), findsNothing);
      expect(find.text('Performance score · 92.50 / 100'), findsOneWidget);
      await tester.ensureVisible(find.text('View all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View all'));
      await tester.pumpAndSettle();
      expect(find.text('By Topic'), findsOneWidget);
      await tester.tap(find.text('All Attempts'));
      await tester.pumpAndSettle();
      expect(find.byType(SavedRehearsalTile), findsNWidgets(2));
      expect(find.text('Older rehearsal'), findsOneWidget);
      expect(find.text('Not scored'), findsOneWidget);
      await tester.ensureVisible(find.text('Latest rehearsal'));
      await tester.tap(find.text('Latest rehearsal'));
      await tester.pumpAndSettle();
      expect(find.byType(SessionDetailsScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await state.activateAuthenticatedUser(
        userId: 'student-b',
        email: 'b@example.test',
      );
      await tester.pumpAndSettle();
      expect(find.text('Latest rehearsal'), findsNothing);
      expect(find.text('Older rehearsal'), findsNothing);
      expect(find.text('No rehearsals yet'), findsOneWidget);
    },
  );

  testWidgets(
    'saved report View Progress still opens Progress after tab insertion',
    (tester) async {
      final state = AppState();
      state.setCurrentReport(fixture.makeSession());
      await tester.pumpWidget(harness(state, home: const ReportScreen()));
      final save = find.byKey(const Key('save_progress'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Your progress'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        MainShell.progressIndex,
      );
    },
  );
}
