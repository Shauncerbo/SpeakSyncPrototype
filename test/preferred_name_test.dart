import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/auth_service.dart';
import 'package:speaksync_prototype/data/dummy_data.dart';
import 'package:speaksync_prototype/models/app_preferences.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/models/user_model.dart';
import 'package:speaksync_prototype/screens/authenticated_home.dart';
import 'package:speaksync_prototype/screens/main_shell.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';

import 'support/fake_auth_service.dart';

class _Local extends HiveRepository {
  User? profile;
  String? name;
  bool pending = false;
  bool tutorial = false;
  bool fail = false;
  @override
  User? getUserProfile([String userId = 'demo-user']) => profile;
  @override
  Future<void> saveUserProfile(User user) async => profile = user;
  @override
  AppPreferences? getPreferences([String userId = 'demo-user']) =>
      profile == null ? null : initialPreferences.copyWith(userId: userId);
  @override
  List<PracticeSession> getPracticeSessions([String userId = 'demo-user']) =>
      [];
  @override
  List<PracticeSession> getTopicHistory(String userId) => [];
  @override
  bool hasCompletedTutorial(String userId) => tutorial;
  @override
  Future<void> markTutorialCompleted(String userId) async => tutorial = true;
  @override
  Future<void> beginWelcome(String userId) async => pending = true;
  @override
  bool welcomePending(String userId) => pending;
  @override
  String? preferredName(String userId) => name;
  @override
  Future<void> savePreferredName(String userId, String? value) async {
    if (fail) throw const StorageException('Test failure');
    pending = false;
    name = value;
  }
}

void main() {
  late _Local repo;
  late AppState state;
  late FakeAuthService auth;
  setUp(() async {
    repo = _Local();
    state = AppState(repository: repo, useDemoData: false);
    auth = FakeAuthService(
      currentUser: const AuthUser(
        uid: 'student',
        email: 'student@example.com',
        displayName: 'Real Student',
        emailVerified: true,
      ),
    );
    // Registration prepares the profile before the verified route opens.
    await state.activateAuthenticatedUser(
      userId: 'student',
      email: 'student@example.com',
      displayName: 'Real Student',
    );
  });
  tearDown(() => auth.dispose());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      AuthServiceScope(
        service: auth,
        child: AppStateScope(
          notifier: state,
          child: MaterialApp(
            home: const AuthenticatedHome(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What should we call you?'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).maxLength, 30);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'welcome precedes tutorial; settings edit and removal update Home',
    (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '  Sam  ');
      await tap(tester, 'Continue');
      expect(repo.name, 'Sam');
      expect(find.byKey(const Key('speaksync_tutorial')), findsOneWidget);
      await tap(tester, 'Skip');
      expect(find.text('Hello, Sam!'), findsOneWidget);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tap(tester, 'Settings');
      await tap(tester, 'Preferred Name');
      expect(find.text('Optional'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).decoration?.labelText,
        'Name',
      );
      await tester.enterText(find.byType(TextField), 'Jamie');
      await tap(tester, 'Save');
      await tap(tester, 'Home');
      expect(find.text('Hello, Jamie!'), findsOneWidget);
      await tap(tester, 'Settings');
      await tap(tester, 'Preferred Name');
      await tap(tester, 'Remove');
      await tap(tester, 'Home');
      expect(find.text('Welcome to SpeakSync!'), findsOneWidget);
      expect(repo.name, isNull);
      expect(repo.tutorial, isTrue);
    },
  );

  testWidgets(
    'Skip discards input even after failed Continue on a compact screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      await tester.enterText(find.byType(TextField), 'A' * 35);
      expect(
        tester
            .widget<TextField>(find.byType(TextField))
            .controller!
            .text
            .length,
        30,
      );
      repo.fail = true;
      await tap(tester, 'Continue');
      expect(state.shouldShowWelcome, isTrue);
      expect(find.textContaining('Could not save'), findsOneWidget);
      repo.fail = false;
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      await tap(tester, 'Skip');
      expect(repo.name, isNull);
      expect(state.shouldShowWelcome, isFalse);
      expect(find.byKey(const Key('speaksync_tutorial')), findsOneWidget);
    },
  );
}
