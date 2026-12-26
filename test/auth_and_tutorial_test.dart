import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/auth_service.dart';
import 'package:speaksync_prototype/register.dart';
import 'package:speaksync_prototype/screens/settings_screens.dart';
import 'package:speaksync_prototype/state/app_state.dart';

void main() {
  testWidgets(
    'saved data dialog opens and closes immediately with reduced motion',
    (tester) async {
      await tester.pumpWidget(
        AppStateScope(
          notifier: AppState(),
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await tester.ensureVisible(find.text('Saved rehearsal data'));
      await tester.tap(find.text('Saved rehearsal data'));
      await tester.pump();
      final dialog = find.byType(AlertDialog);
      final route = ModalRoute.of(tester.element(dialog))!;
      expect(route.animation!.value, 1);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.pump();
      expect(dialog, findsNothing);
    },
  );

  test(
    'email validation accepts normal addresses and rejects malformed input',
    () {
      expect(AuthService.isValidEmail('student@example.edu.ph'), isTrue);
      expect(AuthService.isValidEmail('student+speech@example.com'), isTrue);
      expect(AuthService.isValidEmail('student@example'), isFalse);
      expect(AuthService.isValidEmail('student @example.com'), isFalse);
      expect(AuthService.isValidEmail('@example.com'), isFalse);
    },
  );

  for (final reduce in [true, false]) {
    testWidgets(
      'tutorial responds during rapid Next, Back and Skip (reduced: $reduce)',
      (tester) async {
        await tester.pumpWidget(
          AppStateScope(
            notifier: AppState(),
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduce),
                child: child!,
              ),
              home: const Scaffold(body: SettingsScreen()),
            ),
          ),
        );
        await tester.ensureVisible(find.text('Help and Instructions'));
        await tester.tap(find.text('Help and Instructions'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('open_speaksync_tutorial')));
        await tester.pumpAndSettle();
        final tutorial = find.byKey(const Key('speaksync_tutorial'));
        final content = find.descendant(
          of: tutorial,
          matching: find.byType(AnimatedSwitcher),
        );
        expect(
          tester.widget<AnimatedSwitcher>(content.first).duration,
          reduce ? Duration.zero : const Duration(milliseconds: 170),
        );
        await tester.tap(find.byKey(const Key('tutorial_next')));
        await tester.pump();
        expect(find.text('2 of 4'), findsOneWidget);
        expect(
          find.descendant(of: tutorial, matching: find.byType(SlideTransition)),
          findsNothing,
        );
        expect(
          find.descendant(of: tutorial, matching: find.byType(ScaleTransition)),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('tutorial_back')));
        await tester.pump();
        expect(find.text('1 of 4'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dismiss_speaksync_tutorial')));
        await tester.pumpAndSettle();
        expect(tutorial, findsNothing);
      },
    );
  }

  testWidgets('registration uses the Email Address label', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('SHS Email Address'), findsNothing);
  });

  testWidgets('Help can reopen the dismissible SpeakSync tutorial', (
    tester,
  ) async {
    await tester.pumpWidget(
      AppStateScope(
        notifier: AppState(),
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.ensureVisible(find.text('Help and Instructions'));
    await tester.tap(find.text('Help and Instructions'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_speaksync_tutorial')));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('speaksync_tutorial')), findsOneWidget);
    expect(find.text('Start a rehearsal'), findsOneWidget);
    expect(find.text('1 of 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tutorial_next')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Choose a speech type'), findsOneWidget);
    expect(find.textContaining('require a reference script'), findsOneWidget);
    expect(find.textContaining('Impromptu needs no script'), findsOneWidget);
    expect(find.text('2 of 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tutorial_next')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Select monitoring'), findsOneWidget);
    expect(find.textContaining('Live feedback is optional'), findsOneWidget);
    expect(
      find.textContaining('Internet is required to start'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('tutorial_next')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Review your progress'), findsOneWidget);
    expect(find.textContaining("I'm Ready"), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tutorial_next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('speaksync_tutorial')), findsNothing);
  });

  testWidgets('tutorial can be deliberately skipped', (tester) async {
    await tester.pumpWidget(
      AppStateScope(
        notifier: AppState(),
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );
    await tester.ensureVisible(find.text('Help and Instructions'));
    await tester.tap(find.text('Help and Instructions'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_speaksync_tutorial')));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const Key('dismiss_speaksync_tutorial')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('speaksync_tutorial')), findsNothing);
  });
}
