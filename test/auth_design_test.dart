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
    bool keepSignedIn = true,
  }) async {
    signInCalls++;
    await gate.future;
    throw const AuthFailure('invalid-credential', 'Try again.');
  }
}

void main() {
  for (final keep in [true, false]) {
    testWidgets('login submits keep-signed-in choice $keep', (tester) async {
      final auth = FakeAuthService();
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        AuthServiceScope(
          service: auth,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const LoginScreen(),
            routes: {'/home': (_) => const Scaffold(body: Text('Signed in'))},
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('login_email')),
        'student@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('login_password')),
        'password',
      );
      final checkbox = find.byKey(const Key('keep_signed_in'));
      await tester.ensureVisible(checkbox);
      if (!keep) await tester.tap(checkbox);
      await tester.pump();
      expect(tester.widget<CheckboxListTile>(checkbox).value, keep);
      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(auth.lastKeepSignedIn, keep);
      expect(find.text('Signed in'), findsOneWidget);
    });
  }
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
        tester.binding.platformDispatcher.platformBrightnessTestValue = online
            ? Brightness.dark
            : Brightness.light;
        addTearDown(
          tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
        );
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
        expect(find.byKey(const Key('splash_waves')), findsOneWidget);
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.light,
        );
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
          navy,
        );
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(
          Theme.of(tester.element(find.byType(OnboardingScreen))).brightness,
          Brightness.light,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'reduced motion jumps both ways, updates dots and allows swipes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const OnboardingScreen(),
        ),
      );
      final pages = find.byKey(const Key('onboarding_pages'));
      final controller = tester.widget<PageView>(pages).controller!;
      final dots = find.byType(AnimatedContainer);
      final activeWidth = tester.getSize(dots.first).width;
      final inactiveWidth = tester.getSize(dots.at(1)).width;
      expect(activeWidth, greaterThan(inactiveWidth));
      Future<void> move(Finder button, int index) async {
        await tester.tap(button);
        await tester.pump();
        expect(controller.page, index.toDouble());
        expect(
          tester.widgetList<AnimatedContainer>(dots).map((dot) => dot.duration),
          everyElement(Duration.zero),
        );
        await tester.pump();
        expect(tester.getSize(dots.at(index)).width, activeWidth);
        expect(tester.getSize(dots.at(1 - index)).width, inactiveWidth);
      }

      await move(find.byKey(const Key('onboarding_next')), 1);
      await move(find.text('Back'), 0);
      await tester.drag(pages, Offset(-tester.getSize(pages).width * .8, 0));
      await tester.pumpAndSettle();
      expect(controller.page, 1);
    },
  );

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
    expect(find.byKey(const Key('splash_waves')), findsOneWidget);
    expect(find.bySemanticsLabel('SpeakSync'), findsOneWidget);
    expect(find.text('Practice. Improve. Speak.'), findsOneWidget);
    expect(find.byKey(const Key('splash_waveform')), findsNothing);
    expect(find.bySemanticsLabel('Starting SpeakSync'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });
}
