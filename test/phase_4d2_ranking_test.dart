import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/models/user_model.dart';
import 'package:speaksync_prototype/models/rehearsal_session.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/screens/rehearsals_screen.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';
import 'phase_4d1_overall_scoring_test.dart' as fixture;

PracticeSession measured(
  String id,
  double score,
  int day, {
  String uid = 'uid-a',
  String title = 'Public Speaking',
  String speechType = 'Impromptu',
  bool saved = true,
}) {
  // P=100, F=85, C=100. Adjust valid pose time to produce the desired score.
  final goodUs = ((score - 70.5) * 4 * 500000).round();
  return fixture.makeSession(
    id: id,
    ownerUserId: uid,
    isStoredRehearsal: saved,
    dateTime: DateTime(2026, 1, day),
    title: title,
    speechType: speechType,
    goodUs: goodUs,
    poseUs: 50000000,
    facingUs: 60000000,
    faceUs: 60000000,
  );
}

TopicAttemptGroup group(
  Iterable<PracticeSession> attempts, {
  String uid = 'uid-a',
}) => TopicAttemptTracking.groupSessions(attempts, userId: uid).single;

void main() {
  test('signed zero is an exact tie resolved by recency', () {
    expect(
      TopicAttemptTracking.compareRanking(
        TopicRankingEvidence(
          overallScore: -0.0,
          fillersPerMinute: 3,
          wordsPerMinute: 140,
          posturePercentage: 0,
          date: DateTime(2026, 1, 2),
          sessionId: 'new',
        ),
        TopicRankingEvidence(
          overallScore: 0.0,
          fillersPerMinute: 3,
          wordsPerMinute: 140,
          posturePercentage: 0,
          date: DateTime(2026, 1, 1),
          sessionId: 'old',
        ),
      ),
      lessThan(0),
    );
  });
  test(
    'repeated input of one saved session cannot fabricate a Best Attempt',
    () {
      final s = measured('a', 85, 1);
      final g = group([s, s]);
      expect(g.attempts, hasLength(1));
      expect(g.rankedAttempts, hasLength(1));
      expect(g.bestAttempt, isNull);
    },
  );
  test('A: full topic ranking keeps chronological attempt numbers', () {
    final attempts = [
      measured('a1', 74.25, 1),
      measured('a2', 81.5, 2),
      measured('a3', 90.25, 3),
      measured('a4', 86.75, 4),
      measured('a5', 94.5, 5),
    ];
    final g = group(attempts.reversed);
    expect(g.attempts.map((s) => s.id), ['a1', 'a2', 'a3', 'a4', 'a5']);
    expect(g.rankedAttempts.map((s) => s.id), ['a5', 'a3', 'a4', 'a2', 'a1']);
    expect(g.bestAttempt?.id, 'a5');
    expect(g.attemptNumberFor('a5'), 5);
    expect(g.performanceRankFor('a5'), 1);
  });

  test('B, C, D, L: earlier best, exact ties, precision, and ID tie-break', () {
    final earlier = group([
      measured('a1', 95, 1),
      measured('a2', 82, 2),
      measured('a3', 88, 3),
    ]);
    expect(earlier.rankedAttempts.map((s) => s.id), ['a1', 'a3', 'a2']);
    expect(earlier.bestAttempt?.id, 'a1');
    final equal = group([
      measured('a1', 90, 1),
      measured('a2', 90, 2),
      measured('a3', 85, 3),
    ]);
    expect(equal.rankedAttempts.map((s) => s.id), ['a2', 'a1', 'a3']);
    final precise = group([
      measured('a3', 92.499, 3),
      measured('a2', 92.501, 2),
      measured('a1', 92.504, 1),
    ]);
    expect(precise.rankedAttempts.map((s) => s.id), ['a1', 'a2', 'a3']);
    expect(
      precise.rankedAttempts.map(
        (s) => s.rankableOverallScore!.toStringAsFixed(2),
      ),
      ['92.50', '92.50', '92.50'],
    );
    expect(precise.bestAttemptTieNote, contains('match after rounding'));
    final sameTime = group([measured('z', 90, 1), measured('a', 90, 1)]);
    expect(sameTime.rankedAttempts.map((s) => s.id), ['a', 'z']);
    expect(sameTime.bestAttempt?.id, 'a');
    expect(
      TopicAttemptTracking.compareRanking(
        TopicRankingEvidence(
          overallScore: 0,
          fillersPerMinute: 3,
          wordsPerMinute: 140,
          posturePercentage: 0,
          date: DateTime(2026),
          sessionId: 'zero',
        ),
        TopicRankingEvidence(
          overallScore: 1,
          fillersPerMinute: 3,
          wordsPerMinute: 140,
          posturePercentage: 0,
          date: DateTime(2026),
          sessionId: 'one',
        ),
      ),
      greaterThan(0),
    );
  });

  test(
    'E, J, K: invalid scores stay in history, one score has no Best Attempt',
    () {
      final good1 = measured('a2', 85, 2), good2 = measured('a4', 91, 4);
      final missing = fixture.makeSession(
        id: 'a1',
        ownerUserId: 'uid-a',
        isStoredRehearsal: true,
        dateTime: DateTime(2026, 1, 1),
        storeOverall: false,
      );
      final legacy = fixture.makeSession(
        id: 'a3',
        ownerUserId: 'uid-a',
        isStoredRehearsal: true,
        dateTime: DateTime(2026, 1, 3),
        overallPolicy: 'legacy',
        overrideOverall: 99,
      );
      final g = group([legacy, good2, missing, good1]);
      expect(g.attempts.map((s) => s.id), ['a1', 'a2', 'a3', 'a4']);
      expect(g.rankedAttempts.map((s) => s.id), ['a4', 'a2']);
      expect(g.bestAttempt?.id, 'a4');
      final one = group([missing, good1, legacy]);
      expect(one.rankedAttempts.single.id, 'a2');
      expect(one.rankingAvailable, isFalse);
      expect(one.bestAttempt, isNull);
      expect(one.performanceRankFor('a2'), isNull);
      final none = group([missing, legacy]);
      expect(none.rankedAttempts, isEmpty);
      expect(none.attempts.length, 2);
    },
  );

  test('F and M: adding or deleting attempts changes best dynamically', () {
    final a = measured('a1', 85, 1),
        b = measured('a2', 90, 2),
        c = measured('a3', 95, 3);
    expect(group([a, b]).bestAttempt?.id, 'a2');
    expect(group([a, b, c]).bestAttempt?.id, 'a3');
    expect(group([a, b]).bestAttempt?.id, 'a2');
    expect(group([a]).bestAttempt, isNull);
  });

  test(
    'G, H, I: explicit account, speech type, and normalized topic isolation',
    () {
      final a = measured('a', 85, 1), b = measured('b', 90, 2, uid: 'uid-b');
      final matching = measured('c', 92, 3, title: ' Public-Speaking! ');
      final prepared = measured('p', 90, 2, speechType: 'Prepared');
      final persuasive = measured('v', 90, 2, speechType: 'Persuasive');
      final other = measured('other', 90, 2, title: 'Another Topic');
      final all = [a, b, matching, prepared, persuasive, other];
      final groups = TopicAttemptTracking.groupSessions(all, userId: 'uid-a');
      expect(groups.length, 4);
      expect(
        groups
            .singleWhere(
              (g) => g.speechType == 'Impromptu' && g.attempts.length == 2,
            )
            .attempts
            .map((s) => s.id),
        ['a', 'c'],
      );
      expect(groups.expand((g) => g.attempts).any((s) => s.id == 'b'), isFalse);
      expect(
        TopicAttemptTracking.groupSessions(
          all,
          userId: 'uid-b',
        ).single.attempts.single.id,
        'b',
      );
      expect(TopicAttemptTracking.groupSessions(all, userId: null), isEmpty);
      expect(
        TopicAttemptTracking.groupSessions(all, userId: ' uid-a '),
        isEmpty,
      );
    },
  );

  test(
    'invalid policies, evidence, prototype, unsaved and nonfinite results never rank',
    () {
      final samples = <PracticeSession>[
        fixture.makeSession(
          id: 'pace',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          pacePolicy: 'old',
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'filler',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          fillerPolicy: 'old',
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'overall',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overallPolicy: null,
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'wrong',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overrideOverall: 50,
        ),
        fixture.makeSession(
          id: 'bad-pace',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overridePace: 80,
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'bad-filler',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overrideFiller: 50,
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'missing',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          poseUs: null,
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'invalid',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          facingUs: 61000000,
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'short',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          poseUs: 2000000,
          goodUs: 1000000,
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'disabled',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          monitorCamera: false,
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'silent',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          transcript: '',
          overrideOverall: 92.5,
        ),
        fixture.makeSession(
          id: 'nan',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overrideOverall: double.nan,
        ),
        fixture.makeSession(
          id: 'inf',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overrideOverall: double.infinity,
        ),
        fixture.makeSession(
          id: 'negative',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overrideOverall: -1,
        ),
        fixture.makeSession(
          id: 'over',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          overrideOverall: 101,
        ),
        fixture.makeSession(
          id: 'prototype',
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          prototype: true,
          overrideOverall: 92.5,
        ),
        measured('unsaved', 90, 1, saved: false),
      ];
      final g = group(samples);
      expect(g.attempts.length, samples.length);
      expect(g.rankedAttempts, isEmpty);
      expect(g.bestAttempt, isNull);
    },
  );

  test('coverage uses precise valid time and never invents old values', () {
    final s = measured('a', 90, 1);
    expect(s.postureCoverage, closeTo(100 * 50 / 60, 1e-9));
    expect(s.cameraCoverage, 100);
    final old = fixture.makeSession(
      ownerUserId: 'uid-a',
      poseUs: null,
      faceUs: null,
    );
    expect(old.postureCoverage, isNull);
    expect(old.cameraCoverage, isNull);
    expect(fixture.makeSession(goodUs: -1).postureCoverage, isNull);
    expect(fixture.makeSession(facingUs: 61000000).cameraCoverage, isNull);
  });

  testWidgets('ranking survives Hive reopen, deletion and account switching', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    late Directory dir;
    var repo = HiveRepository();
    late AppState state;
    try {
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('speaksync-ranking-');
        await repo.initializeStorage(storagePath: dir.path);
        for (final uid in ['uid-a', 'uid-b']) {
          await repo.saveUserProfile(
            User(
              userId: uid,
              firstName: 'Test',
              lastName: 'User',
              email: '$uid@example.test',
              createdAt: DateTime(2026),
            ),
          );
        }
        for (final s in [
          measured('a1', 85, 1, saved: false),
          measured('a2', 90, 2, saved: false),
          measured('a3', 95, 3, saved: false),
        ]) {
          expect(
            await repo.saveCompletedRehearsal(
              practiceSession: s,
              userId: 'uid-a',
            ),
            isTrue,
          );
        }
        await repo.saveCompletedRehearsal(
          practiceSession: measured('b1', 91, 1, uid: 'uid-b', saved: false),
          userId: 'uid-b',
        );
        await repo.saveRehearsalSession(
          RehearsalSession(
            sessionId: 'b-incomplete',
            userId: 'uid-b',
            speechTitle: 'Public Speaking',
            speechType: 'Impromptu',
            languageMode: 'English',
            targetDurationSeconds: 60,
            durationSeconds: 10,
            sessionDate: DateTime(2026, 1, 2),
            liveAlertsEnabled: true,
            bodyLanguageEnabled: true,
            fillerWordEnabled: true,
            speakingPaceEnabled: true,
            cameraAttentionEnabled: true,
          ),
        );
        await Hive.close();
        repo = HiveRepository();
        await repo.initializeStorage(storagePath: dir.path);
        state = AppState(repository: repo, useDemoData: false);
        await state.initialize();
        await state.activateAuthenticatedUser(
          userId: 'uid-a',
          email: 'uid-a@example.test',
        );
      });
      final g = group(state.sessions);
      expect(g.rankedAttempts.map((s) => s.id), ['a3', 'a2', 'a1']);
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: const MaterialApp(home: Scaffold(body: RehearsalsScreen())),
        ),
      );
      await tester.pump();
      final topicTile = find.byKey(ValueKey(g.key));
      await tester.scrollUntilVisible(topicTile, 100);
      await tester.ensureVisible(topicTile);
      await tester.pumpAndSettle();
      expect(find.textContaining('Best Attempt 3 · 95.00'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey(g.key)));
      await tester.pumpAndSettle();
      expect(find.byType(TopicAttemptsScreen), findsOneWidget);
      expect(find.text('Best Attempt: Attempt 3'), findsOneWidget);
      expect(find.text('95.00'), findsWidgets);
      expect(find.text('Attempt Ranking'), findsOneWidget);
      final rank1 = find.byKey(const Key('ranked_attempt_a3'));
      final rank2 = find.byKey(const Key('ranked_attempt_a2'));
      final rank3 = find.byKey(const Key('ranked_attempt_a1'));
      expect(
        find.descendant(of: rank1, matching: find.text('#1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rank1, matching: find.text('Attempt 3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rank1, matching: find.text('BEST ATTEMPT')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rank1,
          matching: find.text('Overall Performance Score'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rank2, matching: find.text('BEST ATTEMPT')),
        findsNothing,
      );
      expect(
        tester.getTopLeft(rank1).dy,
        lessThan(tester.getTopLeft(rank2).dy),
      );
      expect(
        tester.getTopLeft(rank2).dy,
        lessThan(tester.getTopLeft(rank3).dy),
      );
      expect(
        tester.getTopLeft(rank3).dy,
        lessThan(tester.getTopLeft(find.text('Performance Changes')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Performance Changes')).dy,
        lessThan(tester.getTopLeft(find.text('Attempt History')).dy),
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('topic_attempt_1'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('topic_attempt_2'))).dy,
        ),
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('topic_attempt_2'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('topic_attempt_3'))).dy,
        ),
      );
      await tester.ensureVisible(find.byKey(const Key('ranked_attempt_a3')));
      await tester.tap(find.byKey(const Key('ranked_attempt_a3')));
      await tester.pumpAndSettle();
      expect(find.text('Session Details'), findsOneWidget);
      expect(find.text('Visual analysis coverage'), findsOneWidget);
      expect(find.textContaining('Posture: 83.3%'), findsOneWidget);
      await tester.runAsync(
        () async => state.activateAuthenticatedUser(
          userId: 'uid-b',
          email: 'uid-b@example.test',
        ),
      );
      await tester.pump();
      expect(
        find.text('This report is unavailable for the current account.'),
        findsOneWidget,
      );
      await tester.runAsync(
        () async => state.activateAuthenticatedUser(
          userId: 'uid-a',
          email: 'uid-a@example.test',
        ),
      );
      await tester.pump();
      expect(find.text('Session Details'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await repo.deleteSessionWithRelatedData('a3');
        await state.activateAuthenticatedUser(
          userId: 'uid-a',
          email: 'uid-a@example.test',
        );
      });
      await tester.pump();
      expect(find.text('Best Attempt: Attempt 2'), findsOneWidget);
      await tester.runAsync(() async {
        await repo.deleteSessionWithRelatedData('a2');
        await state.activateAuthenticatedUser(
          userId: 'uid-a',
          email: 'uid-a@example.test',
        );
      });
      await tester.pump();
      expect(find.text('One eligible attempt'), findsOneWidget);
      expect(find.text('Attempt Ranking'), findsOneWidget);
      expect(find.byKey(const Key('ranked_attempt_a1')), findsNothing);
      expect(
        find.textContaining('Ranking requires at least two eligible attempts'),
        findsOneWidget,
      );
      expect(find.textContaining('Best Attempt:'), findsNothing);
      expect(find.text('85.00'), findsWidgets);
      await tester.runAsync(
        () async => state.activateAuthenticatedUser(
          userId: 'uid-b',
          email: 'uid-b@example.test',
        ),
      );
      await tester.pump();
      expect(
        find.text('This topic is unavailable for the current account.'),
        findsOneWidget,
      );
      expect(find.text('Best Attempt: Attempt 2'), findsNothing);
      expect(
        group(state.sessions, uid: 'uid-b').rankedAttempts.single.id,
        'b1',
      );
      final bHistory = group(state.topicHistory, uid: 'uid-b');
      expect(bHistory.attempts, hasLength(2));
      expect(bHistory.rankedAttempts, hasLength(1));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Attempts'));
      await tester.pumpAndSettle();
      expect(find.text('Incomplete · Report unavailable'), findsOneWidget);
      await tester.tap(find.text('By Topic'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(bHistory.key)));
      await tester.pumpAndSettle();
      expect(find.text('INCOMPLETE'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('topic_attempt_2')));
      await tester.tap(find.byKey(const Key('topic_attempt_2')));
      await tester.pumpAndSettle();
      expect(find.text('Incomplete rehearsal'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    } finally {
      await tester.runAsync(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
    }
  });
}
