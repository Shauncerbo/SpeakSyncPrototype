import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/auth_service.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/screens/authenticated_home.dart';
import 'package:speaksync_prototype/screens/email_verification_screen.dart';
import 'package:speaksync_prototype/screens/main_shell.dart';
import 'package:speaksync_prototype/screens/settings_screens.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/widgets/app_tutorial.dart';
import 'package:speaksync_prototype/widgets/common_widgets.dart';

import 'support/fake_auth_service.dart';

class _StorageFailureState extends AppState {
  _StorageFailureState() : super(useDemoData: false);

  @override
  Future<void> activateAuthenticatedUser({
    required String userId,
    required String email,
    String? displayName,
    String? firstName,
    String? middleName,
    String? lastName,
  }) async {
    throw StateError('Synthetic storage failure');
  }
}

class _SignOutFailure extends FakeAuthService {
  _SignOutFailure()
    : super(
        currentUser: const AuthUser(
          uid: 'verification-test',
          email: 'student@example.test',
          displayName: 'Student',
          emailVerified: false,
        ),
      );

  @override
  Future<void> signOut() async =>
      throw StateError('Synthetic sign-out failure');
}

Widget _harness(
  AppState state,
  Widget home, {
  FakeAuthService? auth,
  bool largeText = false,
}) => AuthServiceScope(
  service: auth ?? const UnavailableAuthService(),
  child: AppStateScope(
    notifier: state,
    child: MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(largeText ? 1.8 : 1),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
        ),
        child: child!,
      ),
      home: home,
    ),
  ),
);

void main() {
  testWidgets(
    'settings do not advertise unused alert-frequency control and preserve stored preference',
    (tester) async {
      final state = AppState();
      await state.updatePreferences(
        state.preferences.copyWith(alertFrequency: 'Frequent'),
      );
      final liveBefore = state.preferences.liveFeedback;
      await tester.pumpWidget(
        _harness(state, const Scaffold(body: SettingsScreen())),
      );
      expect(find.text('Alert frequency'), findsNothing);
      final toggle = find.byKey(const Key('settings_live_feedback'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(state.preferences.liveFeedback, !liveBefore);
      expect(state.preferences.alertFrequency, 'Frequent');
    },
  );
  test('status text colors contrast against light and tinted surfaces', () {
    for (final color in [warningOrange, successGreen, errorRed]) {
      final tinted = Color.alphaBlend(color.withValues(alpha: .08), surface);
      final foreground = statusTextColor(color).computeLuminance();
      for (final background in [surface, tinted]) {
        expect(
          (background.computeLuminance() + .05) / (foreground + .05),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });

  testWidgets('standard page transitions respect reduced motion', (
    tester,
  ) async {
    const child = Text('Destination');
    await tester.pumpWidget(
      _harness(
        AppState(useDemoData: false),
        Builder(
          builder: (context) {
            final result = Theme.of(context).pageTransitionsTheme
                .buildTransitions(
                  MaterialPageRoute<void>(builder: (_) => child),
                  context,
                  const AlwaysStoppedAnimation(.5),
                  const AlwaysStoppedAnimation(0.0),
                  child,
                );
            expect(identical(result, child), isTrue);
            return result;
          },
        ),
      ),
    );
  });

  testWidgets(
    'storage warning stays within safe area and secondary tab back goes Home',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(568, 320);
      addTearDown(tester.view.reset);
      final state = AppState(
        useDemoData: false,
        initialStorageError: 'Synthetic private path',
      );
      await tester.pumpWidget(
        _harness(
          state,
          const MainShell(initialIndex: MainShell.progressIndex),
          largeText: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byType(MaterialBanner)).dy,
        greaterThanOrEqualTo(28),
      );
      expect(find.textContaining('Synthetic private path'), findsNothing);
      await tester.ensureVisible(find.text('Dismiss'));
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(state.storageError, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Start Practice'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('local account error is scrollable, exposes retry and sign out', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(568, 320);
    addTearDown(tester.view.reset);
    final auth = FakeAuthService(
      currentUser: const AuthUser(
        uid: 'verified',
        email: 'student@example.test',
        displayName: 'Student',
        emailVerified: true,
      ),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      _harness(
        _StorageFailureState(),
        const AuthenticatedHome(),
        auth: auth,
        largeText: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Unable to open your local SpeakSync data.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Sign out'));
    await tester.pump();
    expect(find.text('Sign out').hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.text('Unable to open your local SpeakSync data.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced-motion loader and tutorial use static accessible states',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          AppState(useDemoData: false),
          Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  const AppLoadingIndicator(label: 'Loading account'),
                  TextButton(
                    onPressed: () => showSpeakSyncTutorial(context),
                    child: const Text('Open guide'),
                  ),
                ],
              ),
            ),
          ),
          largeText: true,
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('Open guide'));
      await tester.pumpAndSettle();
      final guide = find.byKey(const Key('speaksync_tutorial'));
      expect(
        tester
            .widget<AnimatedSwitcher>(
              find.descendant(
                of: guide,
                matching: find.byType(AnimatedSwitcher),
              ),
            )
            .duration,
        Duration.zero,
      );
      for (var i = 0; i < 4; i++) {
        final next = find.byKey(const Key('tutorial_next'));
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
      }
      expect(guide, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unexpected verification sign-out failure remains recoverable', (
    tester,
  ) async {
    final auth = _SignOutFailure();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      _harness(
        AppState(useDemoData: false),
        const EmailVerificationScreen(),
        auth: auth,
      ),
    );
    final signOut = find.byKey(const Key('verification_sign_out'));
    await tester.ensureVisible(signOut);
    await tester.tap(signOut);
    await tester.pumpAndSettle();
    expect(
      find.text('Unable to sign out right now. Please try again.'),
      findsOneWidget,
    );
    expect(tester.widget<TextButton>(signOut).onPressed, isNotNull);
    expect(auth.currentUser, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
