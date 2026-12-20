import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/screens/main_shell.dart';
import 'package:speaksync_prototype/services/performance_scoring.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';

import 'phase_4d1_overall_scoring_test.dart' show makeSession;

const _uid = 'uid-a';

// Synthetic test-only measurements. The exact equal overall score is checked
// by the existing evaluator against the calculated component values.
PracticeSession _tied(
  String id,
  int day, {
  int words = 140,
  int fillers = 3,
  double posture = 80,
  double camera = 72.5,
  double overall = 85,
  String uid = _uid,
  String topic = 'Public Speaking',
  String type = 'Impromptu',
  bool incomplete = false,
  bool? audioIncomplete = false,
  String? fillerPolicy,
  bool saved = true,
}) => makeSession(
  id: id,
  ownerUserId: uid,
  isStoredRehearsal: saved,
  isIncompleteRehearsal: incomplete,
  dateTime: DateTime(2026, 1, day),
  title: topic,
  speechType: type,
  speechAudioIncomplete: audioIncomplete,
  transcript: [
    ...List.filled(fillers, 'kuan'),
    ...List.filled(words - fillers, 'speech'),
  ].join(' '),
  goodUs: (posture * 500000).round(),
  poseUs: 50000000,
  facingUs: (camera * 600000).round(),
  faceUs: 60000000,
  overrideOverall: overall,
  fillerPolicy: fillerPolicy ?? PerformanceScoringPolicy.fillerId,
);

TopicAttemptGroup _group(Iterable<PracticeSession> sessions) =>
    TopicAttemptTracking.groupSessions(sessions, userId: _uid).single;

TopicRankingEvidence _key({
  double score = 85,
  double fillers = 3,
  double wpm = 140,
  double posture = 80,
  int day = 1,
  String id = 'a',
}) => TopicRankingEvidence(
  overallScore: score,
  fillersPerMinute: fillers,
  wordsPerMinute: wpm,
  posturePercentage: posture,
  date: DateTime(2026, 1, day),
  sessionId: id,
);

void main() {
  test('overall always wins, even when two scores display the same value', () {
    final a = _key(score: 85.004, fillers: 10, wpm: 200, posture: 10, day: 1);
    final b = _key(score: 85.001, fillers: 0, wpm: 150, posture: 100, day: 2);
    expect(
      a.overallScore.toStringAsFixed(2),
      b.overallScore.toStringAsFixed(2),
    );
    expect(TopicAttemptTracking.compareRanking(a, b), lessThan(0));
    expect(TopicAttemptTracking.compareRanking(b, a), greaterThan(0));
  });

  test(
    'exact overall tie uses lower unrounded filler frequency before other criteria',
    () {
      // Both scores are 85; lower filler rate wins despite lower posture and age.
      final older = _tied(
        'lower-filler',
        1,
        fillers: 2,
        posture: 70,
        camera: 77.5,
      );
      final newer = _tied('higher-filler', 2);
      expect(older.rankableOverallScore, 85);
      expect(newer.rankableOverallScore, 85);
      final group = _group([newer, older]);
      expect(group.bestAttempt!.id, older.id);
      expect(group.attemptNumberFor(older.id), 1);
      expect(group.performanceRankFor(older.id), 1);
      expect(group.bestAttemptTieNote, contains('Lower filler frequency'));
      // Tiny differences hidden by normal report rounding must still decide.
      expect(
        TopicAttemptTracking.compareRanking(
          _key(fillers: 2.001, wpm: 200, posture: 20, day: 1),
          _key(fillers: 2.004, wpm: 140, posture: 100, day: 2),
        ),
        lessThan(0),
      );
    },
  );

  test(
    'raw filler rate, not the bounded filler score, resolves a tie at score zero',
    () {
      final a = _tied(
        'fewer',
        1,
        fillers: 21,
        posture: 80,
        camera: 75,
        overall: 60,
      );
      final b = _tied(
        'more',
        2,
        fillers: 22,
        posture: 80,
        camera: 75,
        overall: 60,
      );
      expect(a.performanceScoring.fillers.score, 0);
      expect(b.performanceScoring.fillers.score, 0);
      expect(a.rankableOverallScore, 60);
      expect(b.rankableOverallScore, 60);
      expect(_group([b, a]).bestAttempt!.id, a.id);
    },
  );

  test(
    'equal overall and filler frequency use distance to target, not WPM or posture',
    () {
      final target = _tied('target', 1, posture: 60, camera: 72.5, overall: 80);
      final slow = _tied(
        'slow',
        2,
        words: 112,
        posture: 80,
        camera: 72.5,
        overall: 80,
      );
      expect(target.rankableOverallScore, 80);
      expect(slow.rankableOverallScore, 80);
      final group = _group([target, slow]);
      expect(group.bestAttempt!.id, target.id);
      expect(group.bestAttemptTieNote, contains('closer to the target range'));
      expect(TopicAttemptTracking.paceDistanceFromTarget(139), 1);
      expect(TopicAttemptTracking.paceDistanceFromTarget(140), 0);
      expect(TopicAttemptTracking.paceDistanceFromTarget(155), 0);
      expect(TopicAttemptTracking.paceDistanceFromTarget(170), 0);
      expect(TopicAttemptTracking.paceDistanceFromTarget(171), 1);
      expect(
        TopicAttemptTracking.compareRanking(
          _key(wpm: 180, posture: 10),
          _key(wpm: 120, posture: 90),
        ),
        lessThan(0),
      );
    },
  );

  test(
    'equal distance on either side of range or within range proceeds to posture',
    () {
      expect(
        TopicAttemptTracking.compareRanking(
          _key(wpm: 130, posture: 80),
          _key(wpm: 180, posture: 90),
        ),
        greaterThan(0),
      );
      expect(
        TopicAttemptTracking.compareRanking(
          _key(wpm: 140, posture: 91),
          _key(wpm: 170, posture: 90),
        ),
        lessThan(0),
      );
      expect(
        TopicAttemptTracking.compareRanking(
          _key(wpm: 140, posture: 90, day: 1),
          _key(wpm: 170, posture: 90, day: 2),
        ),
        greaterThan(0),
      );
    },
  );

  test(
    'precise posture breaks tie even when legacy integer percentages match',
    () {
      final high = _tied('precise-high', 1, posture: 80.4, camera: 72.0);
      final low = _tied('precise-low', 2, posture: 80.2, camera: 72.25);
      expect(high.measuredPosturePercentage, low.measuredPosturePercentage);
      expect(high.performanceScoring.posture.score, closeTo(80.4, 1e-9));
      expect(low.performanceScoring.posture.score, closeTo(80.2, 1e-9));
      expect(high.rankableOverallScore, 85);
      expect(low.rankableOverallScore, 85);
      final group = _group([high, low]);
      expect(group.bestAttempt!.id, high.id);
      expect(group.bestAttemptTieNote, contains('Higher acceptable-posture'));
    },
  );

  test(
    'when all performance criteria tie, recency and ID are administrative only',
    () {
      final older = _tied('old', 1);
      final newer = _tied('new', 2, words: 170);
      final byDate = _group([older, newer]);
      expect(byDate.bestAttempt!.id, 'new');
      expect(byDate.bestAttemptTieNote, contains('administrative ordering'));
      final byId = _group([_tied('z', 1), _tied('a', 1, words: 170)]);
      expect(byId.bestAttempt!.id, 'a');
      expect(
        byId.bestAttemptTieNote,
        contains('Session ID determines the order only'),
      );
      expect(
        TopicAttemptTracking.compareRanking(_key(id: 'z'), _key(id: 'a')),
        greaterThan(0),
      );
    },
  );

  test(
    'missing or incompatible evidence remains in history and cannot break ties',
    () {
      final valid = _tied('valid', 1);
      final incomplete = _tied('incomplete', 2, incomplete: true);
      final unknownCapture = _tied('unknown', 3, audioIncomplete: null);
      final oldPolicy = _tied('old-policy', 4, fillerPolicy: 'old-policy');
      final missingPose = makeSession(
        id: 'missing-pose',
        ownerUserId: _uid,
        isStoredRehearsal: true,
        dateTime: DateTime(2026, 1, 5),
        goodUs: null,
        poseUs: null,
        overrideOverall: 85,
      );
      final temporary = _tied('temporary', 6, saved: false);
      final group = _group([
        valid,
        incomplete,
        unknownCapture,
        oldPolicy,
        missingPose,
        temporary,
      ]);
      expect(group.attempts, hasLength(6));
      expect(group.rankedAttempts.map((item) => item.id), ['valid']);
      expect(group.bestAttempt, isNull);
      expect(group.performanceRankFor(valid.id), isNull);
      expect(group.bestAttemptTieNote, isNull);
    },
  );

  test('ties never cross UID, normalized topic or speech-type boundaries', () {
    final groups = TopicAttemptTracking.groupSessions([
      _tied('first', 1, fillers: 2, posture: 70, camera: 77.5),
      _tied('second', 2, topic: ' PUBLIC-SPEAKING! '),
      _tied('other-user', 3, uid: 'uid-b'),
      _tied('other-title', 3, topic: 'Different topic'),
      _tied('other-type', 3, type: 'Prepared'),
    ], userId: _uid);
    expect(groups, hasLength(3));
    final ranked = groups.singleWhere((group) => group.rankingAvailable);
    expect(ranked.rankedAttempts.map((item) => item.id), ['first', 'second']);
    expect(ranked.attempts.map((item) => item.id), ['first', 'second']);
  });

  testWidgets(
    'persisted tie winner and explanation agree in Rehearsals and Progress after Hive reopen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      late Directory directory;
      late AppState state;
      await tester.runAsync(() async {
        directory = await Directory.systemTemp.createTemp('speaksync-6b-ties-');
        var repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        state = AppState(repository: repository, useDemoData: false);
        await state.initialize();
        await state.activateAuthenticatedUser(
          userId: _uid,
          email: 'student@example.test',
        );
        await state.markFirstLoginTutorialCompleted();
        for (final report in [
          _tied('older', 1, fillers: 2, posture: 70, camera: 77.5),
          _tied('newer', 2),
        ]) {
          state.setCurrentReport(report);
          expect(await state.saveCurrentReport(), isTrue);
        }
        await Hive.close();
        repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        state = AppState(repository: repository, useDemoData: false);
        await state.initialize();
        await state.activateAuthenticatedUser(
          userId: _uid,
          email: 'student@example.test',
        );
      });
      try {
        final group = _group(state.topicHistory);
        expect(group.rankedAttempts.map((item) => item.id), ['older', 'newer']);
        expect(group.attempts.map((item) => item.id), ['older', 'newer']);
        expect(group.rankedAttempts.map((item) => item.rankableOverallScore), [
          85.0,
          85.0,
        ]);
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
        await tester.pumpAndSettle();
        final tile = find.byKey(ValueKey(group.key));
        await tester.scrollUntilVisible(tile, 100);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        expect(find.textContaining('Best Attempt 1 · 85.00'), findsOneWidget);
        expect(
          find.textContaining('Lower filler frequency breaks the tie.'),
          findsOneWidget,
        );
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text('Best Attempt: Attempt 1'), findsOneWidget);
        expect(
          find.textContaining('Lower filler frequency breaks the tie.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('ranked_attempt_older')), findsOneWidget);
        expect(find.byKey(const Key('ranked_attempt_newer')), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        expect(find.text('Best Attempt: Attempt 1'), findsOneWidget);
        expect(
          find.textContaining('Lower filler frequency breaks the tie.'),
          findsOneWidget,
        );
        expect(find.text('Performance Changes'), findsOneWidget);
        expect(find.text('Performance Insights'), findsOneWidget);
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
}
