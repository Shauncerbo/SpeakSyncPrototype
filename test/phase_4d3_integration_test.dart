import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/data/dummy_data.dart';
import 'package:speaksync_prototype/models/app_preferences.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/models/practice_settings.dart';
import 'package:speaksync_prototype/models/user_model.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/screens/settings_screens.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';
import 'phase_4d1_overall_scoring_test.dart' as fixture;

class _DelayedRepository extends HiveRepository {
  final profiles = <String, User>{};
  final data = <String, List<PracticeSession>>{};
  Completer<void>? profileGate;
  Completer<bool>? saveGate;

  @override
  User? getUserProfile([String userId = 'demo-user']) => profiles[userId];
  @override
  Future<void> saveUserProfile(User user) async {
    if (user.userId == 'uid-a' && profileGate != null) {
      await profileGate!.future;
    }
    profiles[user.userId] = user;
  }

  @override
  AppPreferences? getPreferences([String userId = 'demo-user']) =>
      initialPreferences.copyWith(userId: userId);
  @override
  bool welcomePending(String userId) => false;
  @override
  String? preferredName(String userId) => null;
  @override
  bool hasCompletedTutorial(String userId) => true;
  @override
  List<PracticeSession> getPracticeSessions([String userId = 'demo-user']) =>
      data[userId] ?? [];
  @override
  List<PracticeSession> getTopicHistory(String userId) => data[userId] ?? [];
  @override
  Future<bool> saveCompletedRehearsal({
    required PracticeSession practiceSession,
    PracticeSettings? settings,
    String userId = 'demo-user',
  }) async => await saveGate!.future;
}

User _user(String id) => User(
  userId: id,
  firstName: id,
  lastName: 'Student',
  email: '$id@example.test',
  createdAt: DateTime(2026),
);

void main() {
  test('legacy score remains visible but unknown capture is not rankable', () {
    final legacy = fixture.makeSession(
      ownerUserId: 'uid-a',
      isStoredRehearsal: true,
      speechAudioIncomplete: null,
    );
    expect(legacy.provisionalOverallScore, isNotNull);
    expect(legacy.rankableOverallScore, isNull);
  });

  test(
    'late user activation cannot replace a newer account or restore after logout',
    () async {
      final repo = _DelayedRepository()..profileGate = Completer<void>();
      repo.profiles['uid-b'] = _user('uid-b');
      repo.data['uid-a'] = [fixture.makeSession(id: 'a', ownerUserId: 'uid-a')];
      repo.data['uid-b'] = [fixture.makeSession(id: 'b', ownerUserId: 'uid-b')];
      final state = AppState(repository: repo, useDemoData: false);
      final old = state.activateAuthenticatedUser(
        userId: 'uid-a',
        email: 'uid-a@example.test',
      );
      await Future<void>.delayed(Duration.zero);
      await state.activateAuthenticatedUser(
        userId: 'uid-b',
        email: 'uid-b@example.test',
      );
      repo.profileGate!.complete();
      await old;
      expect(state.activeUserId, 'uid-b');
      expect(state.currentUserProfile?.userId, 'uid-b');
      expect(state.sessions.map((s) => s.id), ['b']);
      expect(state.isLoading, isFalse);

      repo.profiles.remove('uid-a');
      repo.profileGate = Completer<void>();
      final afterLogout = state.activateAuthenticatedUser(
        userId: 'uid-a',
        email: 'uid-a@example.test',
      );
      await Future<void>.delayed(Duration.zero);
      state.clearAuthenticatedUser();
      repo.profileGate!.complete();
      await afterLogout;
      expect(state.activeUserId, isNull);
      expect(state.currentUserProfile, isNull);
      expect(state.sessions, isEmpty);
    },
  );

  test(
    'a late save cannot load the previous account into the current one',
    () async {
      final repo = _DelayedRepository()..saveGate = Completer<bool>();
      repo.profiles.addAll({'uid-a': _user('uid-a'), 'uid-b': _user('uid-b')});
      repo.data['uid-a'] = [fixture.makeSession(id: 'a', ownerUserId: 'uid-a')];
      repo.data['uid-b'] = [fixture.makeSession(id: 'b', ownerUserId: 'uid-b')];
      final state = AppState(repository: repo, useDemoData: false);
      await state.activateAuthenticatedUser(
        userId: 'uid-a',
        email: 'uid-a@example.test',
      );
      state.setCurrentReport(
        fixture.makeSession(id: 'new-a', ownerUserId: 'uid-a'),
      );
      final saving = state.saveCurrentReport();
      await state.activateAuthenticatedUser(
        userId: 'uid-b',
        email: 'uid-b@example.test',
      );
      repo.saveGate!.complete(true);
      expect(await saving, isTrue);
      expect(state.activeUserId, 'uid-b');
      expect(state.sessions.map((s) => s.id), ['b']);
      expect(state.currentReport, isNull);
    },
  );

  testWidgets('storage fallback explicitly warns a report is temporary', (
    tester,
  ) async {
    final state = AppState(
      initialStorageError: 'storage unavailable',
      useDemoData: false,
    );
    await state.activateAuthenticatedUser(
      userId: 'uid-a',
      email: 'uid-a@example.test',
    );
    state.setCurrentReport(fixture.makeSession(ownerUserId: 'uid-a'));
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: const MaterialApp(home: ReportScreen()),
      ),
    );
    await tester.ensureVisible(find.byKey(const Key('save_progress')));
    await tester.tap(find.byKey(const Key('save_progress')));
    await tester.pump();
    expect(
      find.text(
        'Session is temporary and will not persist after the app closes.',
      ),
      findsOneWidget,
    );
    expect(find.text('Session saved to Progress.'), findsNothing);
    expect(state.hasPersistentStorage, isFalse);
  });

  testWidgets(
    'settings and data dialog do not claim memory-only changes are saved',
    (tester) async {
      final state = AppState(
        initialStorageError: 'storage unavailable',
        useDemoData: false,
      );
      await state.activateAuthenticatedUser(
        userId: 'uid-a',
        email: 'uid-a@example.test',
      );
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
        ),
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_live_feedback')),
      );
      await tester.tap(find.byKey(const Key('settings_live_feedback')));
      await tester.pump();
      expect(
        find.text(
          'Settings are temporary and will not persist after the app closes.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Saved rehearsal data'));
      await tester.tap(find.text('Saved rehearsal data'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Local storage is unavailable. Results and settings are temporary',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('120-second fixture survives report, Hive, detail, and ranking', (
    tester,
  ) async {
    late Directory dir;
    late HiveRepository repo;
    late AppState state;
    const uid = 'fixture-uid';
    final transcript = [
      ...List.filled(6, 'kuan'),
      ...List.filled(306, 'speech'),
    ].join(' ');
    PracticeSession make(String id) => fixture.makeSession(
      id: id,
      ownerUserId: uid,
      transcript: transcript,
      duration: const Duration(seconds: 120),
      goodUs: 92000000,
      poseUs: 100000000,
      facingUs: 95000000,
      faceUs: 100000000,
    );
    final result = make('fixture-1');
    expect(result.speakingPace.totalWords, 312);
    expect(result.speakingPace.wordsPerMinute, 156);
    expect(result.speakingPace.classification, 'Target / Effective');
    expect(result.fillerAnalysis.total, 6);
    expect(result.fillerAnalysis.counts, {'kuan': 6});
    expect(result.fillerAnalysis.perMinute, 3);
    expect(result.fillerAnalysis.classification, 'Low');
    expect(result.performanceScoring.pace.score, 100);
    expect(result.performanceScoring.fillers.score, 85);
    expect(result.performanceScoring.posture.score, 92);
    expect(result.performanceScoring.cameraFacing.score, 95);
    expect(result.provisionalOverallScore, 92.5);
    expect(result.postureCoverage, closeTo(83.3333333333, 1e-9));
    expect(result.cameraCoverage, closeTo(83.3333333333, 1e-9));
    try {
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('speaksync-integration-');
        repo = HiveRepository();
        await repo.initializeStorage(storagePath: dir.path);
        state = AppState(repository: repo, useDemoData: false);
        await state.initialize();
        await state.activateAuthenticatedUser(
          userId: uid,
          email: 'fixture@example.test',
        );
      });
      state.setCurrentReport(result);
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: const MaterialApp(home: ReportScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('312 recognized words'), findsOneWidget);
      expect(find.text('156.0'), findsOneWidget);
      expect(find.text('3.00'), findsOneWidget);
      expect(find.text('92.50 / 100'), findsOneWidget);
      expect(find.textContaining('Posture: 83.3%'), findsOneWidget);
      await tester.runAsync(() async {
        expect(await state.saveCurrentReport(), isTrue);
        state.setCurrentReport(make('fixture-2'));
        expect(await state.saveCurrentReport(), isTrue);
        await repo.saveUserProfile(_user('uid-b'));
        await expectLater(
          repo.saveCompletedRehearsal(
            practiceSession: fixture.makeSession(
              id: 'fixture-1',
              ownerUserId: 'uid-b',
            ),
            userId: 'uid-b',
          ),
          throwsA(isA<StorageException>()),
        );
        state.setCurrentReport(
          fixture.makeSession(
            id: 'fixture-muted',
            ownerUserId: uid,
            transcript: transcript,
            duration: const Duration(seconds: 120),
            goodUs: 92000000,
            poseUs: 100000000,
            facingUs: 95000000,
            faceUs: 100000000,
            speechAudioIncomplete: true,
          ),
        );
        expect(await state.saveCurrentReport(), isTrue);
        await Hive.close();
        repo = HiveRepository();
        await repo.initializeStorage(storagePath: dir.path);
        state = AppState(repository: repo, useDemoData: false);
        await state.initialize();
        await state.activateAuthenticatedUser(
          userId: uid,
          email: 'fixture@example.test',
        );
      });
      final loaded = state.sessions.singleWhere((s) => s.id == 'fixture-1');
      expect(loaded.speakingPace.totalWords, 312);
      expect(loaded.fillerAnalysis.total, 6);
      expect(loaded.provisionalOverallScore, 92.5);
      expect(loaded.postureCoverage, closeTo(83.3333333333, 1e-9));
      final group = TopicAttemptTracking.groupSessions(
        state.topicHistory,
        userId: uid,
      ).single;
      expect(group.attempts, hasLength(3));
      expect(group.rankedAttempts, hasLength(2));
      final muted = state.sessions.singleWhere((s) => s.id == 'fixture-muted');
      expect(muted.speechAudioIncomplete, isTrue);
      expect(muted.textTranscript, transcript);
      expect(muted.provisionalOverallScore, isNull);
      expect(
        repo.getPerformanceReportBySessionId('fixture-muted')!.wordsPerMinute,
        isNull,
      );
      expect(group.performanceRankFor('fixture-muted'), isNull);
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: MaterialApp(home: SessionDetailsScreen(session: loaded)),
        ),
      );
      await tester.pump();
      expect(find.text('312 recognized words'), findsOneWidget);
      expect(find.text('156.0'), findsOneWidget);
      expect(find.text('3.00'), findsOneWidget);
      expect(find.text('92.50 / 100'), findsOneWidget);
      expect(find.textContaining('Posture: 83.3%'), findsOneWidget);
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: MaterialApp(home: SessionDetailsScreen(session: muted)),
        ),
      );
      await tester.pump();
      expect(find.text('Incomplete speech recording'), findsOneWidget);
      expect(
        find.text(
          'Speaking Pace: unavailable because speech recording was interrupted.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Filler frequency: unavailable because speech recording was interrupted.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    } finally {
      await tester.runAsync(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
    }
  });
}
