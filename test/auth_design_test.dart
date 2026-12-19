import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/app.dart';
import 'package:speaksync_prototype/auth_service.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/login.dart';
import 'package:speaksync_prototype/screens/email_verification_screen.dart';
import 'package:speaksync_prototype/screens/splash_onboarding.dart';
import 'package:speaksync_prototype/services/internet_connectivity_service.dart';
import 'package:speaksync_prototype/state/app_state.dart';

import 'support/fake_auth_service.dart';

class _Connectivity implements InternetConnectivity {
  _Connectivity(this.online);
  final bool online;
  @override
  Future<bool> check() async => online;
  @override
  Stream<bool> get statusChanges => const Stream.empty();
}

class _WaitingAuth extends FakeAuthService {
  final gate = Completer<void>();
  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    await gate.future;
    throw const AuthFailure('invalid-credential', 'Try again.');
  }
}

void main() {
  testWidgets('password control, validation and loading remain accessible', (
    tester,
  ) async {
    final auth = _WaitingAuth();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      AuthServiceScope(
        service: auth,
        child: MaterialApp(theme: buildAppTheme(), home: const LoginScreen()),
      ),
    );
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(find.byTooltip('Hide password'), findsOneWidget);
    await tester.tap(find.text('Sign In'));
    await tester.pump();
    expect(find.text('Please enter your email address.'), findsOneWidget);
    expect(auth.signInCalls, 0);
    await tester.enterText(
      find.byKey(const Key('login_email')),
      'student@example.test',
    );
    await tester.enterText(find.byKey(const Key('login_password')), 'password');
    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(auth.signInCalls, 1);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    auth.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Try again.'), findsOneWidget);
  });

  testWidgets(
    'verification stays scrollable with a long email and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = FakeAuthService(
        currentUser: const AuthUser(
          uid: 'test-user',
          email: 'a.very.long.student.email.address@example.test',
          displayName: 'Student',
          emailVerified: false,
        ),
      );
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        AuthServiceScope(
          service: auth,
          child: MaterialApp(
            theme: buildAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const EmailVerificationScreen(),
          ),
        ),
      );
      await tester.ensureVisible(
        find.byKey(const Key('verification_sign_out')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  for (final online in [true, false]) {
    testWidgets(
      'startup ${online ? 'suppresses initial online notice' : 'retains offline warning'}',
      (tester) async {
        final auth = FakeAuthService();
        addTearDown(auth.dispose);
        await tester.pumpWidget(
          SpeakSyncApp(
            appState: AppState(),
            authService: auth,
            internetConnectivity: _Connectivity(online),
            splashDuration: const Duration(seconds: 1),
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const Key('connection_notice')),
          online ? findsNothing : findsOneWidget,
        );
        expect(find.byKey(const Key('splash_waveform')), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingScreen), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('reduced motion disables splash loading animation', (
    tester,
  ) async {
    final auth = FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      AuthServiceScope(
        service: auth,
        child: AppTimingScope(
          splashDuration: const Duration(seconds: 1),
          analysisDuration: Duration.zero,
          deviceCheckDuration: Duration.zero,
          internetConnectivity: _Connectivity(true),
          child: MaterialApp(
            theme: buildAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const SplashScreen(),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('splash_waveform')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });
}
