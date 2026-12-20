import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/models/user_model.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/services/filler_analysis.dart';
import 'package:speaksync_prototype/services/performance_scoring.dart';
import 'package:speaksync_prototype/services/speaking_pace.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';

PracticeSession makeSession({
  String id = 'session-overall',
  String? ownerUserId,
  bool isStoredRehearsal = false,
  bool isIncompleteRehearsal = false,
  DateTime? dateTime,
  String title = 'Public Speaking',
  String speechType = 'Impromptu',
  String languageMode = 'Mixed',
  bool monitorPace = true,
  bool monitorFillers = true,
  bool monitorPosture = true,
  bool monitorCamera = true,
  String? transcript,
  Duration duration = const Duration(seconds: 60),
  int? goodUs = 46000000,
  int? poseUs = 50000000,
  int? facingUs = 57000000,
  int? faceUs = 60000000,
  bool storeOverall = true,
  String? overallPolicy = PerformanceScoringPolicy.overallId,
  String? pacePolicy = PerformanceScoringPolicy.currentId,
  String? fillerPolicy = PerformanceScoringPolicy.fillerId,
  double? overridePace,
  double? overrideFiller,
  double? overrideOverall,
  bool prototype = false,
  bool? speechAudioIncomplete = false,
}) {
  final text =
      transcript ??
      [...List.filled(3, 'kuan'), ...List.filled(137, 'speech')].join(' ');
  final pace = SpeakingPace.fromTranscript(text, duration);
  final fillers = FillerAnalysis.fromTranscript(text, duration);
  final p =
      overridePace ??
      (monitorPace && speechAudioIncomplete != true
          ? PerformanceScoring.proportionalPaceScore(pace.wordsPerMinute)
          : null);
  final f =
      overrideFiller ??
      PerformanceScoring.finalFillerScore(
        fillers,
        duration,
        enabled: monitorFillers && speechAudioIncomplete != true,
      );
  final ps = goodUs == null || poseUs == null || poseUs <= 0
      ? null
      : (100 * goodUs / poseUs).round();
  final cs = facingUs == null || faceUs == null || faceUs <= 0
      ? null
      : (100 * facingUs / faceUs).round();
  final summary = PerformanceScoring.evaluate(
    pace: pace,
    fillers: fillers,
    sessionDuration: duration,
    monitorPace: monitorPace,
    monitorFillers: monitorFillers,
    monitorPosture: monitorPosture,
    monitorCameraFacing: monitorCamera,
    isDemo: false,
    isPrototype: prototype,
    speechAudioIncomplete: speechAudioIncomplete == true,
    proportionalPaceScore: p,
    paceScoringPolicyId: pacePolicy,
    numericalFillerScore: f,
    fillerScoringPolicyId: fillerPolicy,
    storedFillerCounts: fillers.counts,
    posturePercentage: ps,
    goodPostureSeconds: goodUs == null ? null : goodUs ~/ 1000000,
    validPostureSeconds: poseUs == null ? null : poseUs ~/ 1000000,
    cameraFacingPercentage: cs,
    cameraFacingSeconds: facingUs == null ? null : facingUs ~/ 1000000,
    validFaceMilliseconds: faceUs == null ? null : faceUs ~/ 1000,
    postureAcceptableMicroseconds: goodUs,
    postureValidMicroseconds: poseUs,
    cameraFacingMicroseconds: facingUs,
    cameraValidMicroseconds: faceUs,
  );
  return PracticeSession(
    id: id,
    speechAudioIncomplete: speechAudioIncomplete,
    ownerUserId: ownerUserId,
    isStoredRehearsal: isStoredRehearsal,
    isIncompleteRehearsal: isIncompleteRehearsal,
    title: title,
    speechType: speechType,
    languageMode: languageMode,
    dateTime: dateTime ?? DateTime(2026),
    duration: duration,
    overallScore: null,
    paceScore: null,
    fillerScore: null,
    postureScore: ps,
    attentionScore: cs,
    fillerCounts: fillers.counts,
    coachingTips: const [],
    textTranscript: text,
    monitorPace: monitorPace,
    monitorFillers: monitorFillers,
    monitorBodyLanguage: monitorPosture,
    monitorCameraAttention: monitorCamera,
    proportionalPaceScore: p,
    paceScoringPolicyId: pacePolicy,
    numericalFillerScore: f,
    fillerScoringPolicyId: fillerPolicy,
    goodPostureSeconds: goodUs == null ? null : goodUs ~/ 1000000,
    validPostureSeconds: poseUs == null ? null : poseUs ~/ 1000000,
    cameraFacingSeconds: facingUs == null ? null : facingUs ~/ 1000000,
    validFaceAnalysisMilliseconds: faceUs == null ? null : faceUs ~/ 1000,
    postureAcceptableMicroseconds: goodUs,
    postureValidMicroseconds: poseUs,
    cameraFacingMicroseconds: facingUs,
    cameraValidMicroseconds: faceUs,
    numericalOverallScore: storeOverall
        ? overrideOverall ?? summary.candidateOverall
        : null,
    overallScoringPolicyId: storeOverall ? overallPolicy : null,
    isPrototypeData: prototype,
  );
}

void main() {
  test('all required weighted examples and full precision', () {
    const cases = <(double, double, double, double, double)>[
      (100, 100, 100, 100, 100),
      (100, 85, 92, 95, 92.5),
      (80, 70, 60, 90, 74),
      (90, 80, 70, 60, 76),
      (50, 50, 50, 50, 50),
      (0, 0, 0, 0, 0),
      (100, 0, 0, 0, 25),
      (0, 100, 0, 0, 30),
      (0, 0, 100, 0, 25),
      (0, 0, 0, 100, 20),
      (100, 0, 100, 100, 70),
      (94.2857142857, 76.6666666667, 87.5, 92.5, 86.9464285714),
    ];
    expect(
      PerformanceScoring.paceWeight +
          PerformanceScoring.fillerWeight +
          PerformanceScoring.postureWeight +
          PerformanceScoring.cameraFacingWeight,
      closeTo(1, 1e-12),
    );
    for (final (p, f, b, c, expected) in cases) {
      final score = PerformanceScoring.weightedOverall(
        pace: p,
        fillers: f,
        posture: b,
        cameraFacing: c,
      )!;
      expect(score, closeTo(expected, 1e-9));
      expect(score.toStringAsFixed(2), expected.toStringAsFixed(2));
    }
    for (final invalid in <double?>[
      null,
      -1,
      101,
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ]) {
      for (var position = 0; position < 4; position++) {
        final values = <double?>[80, 80, 80, 80];
        values[position] = invalid;
        expect(
          PerformanceScoring.weightedOverall(
            pace: values[0],
            fillers: values[1],
            posture: values[2],
            cameraFacing: values[3],
          ),
          isNull,
        );
      }
    }
  });

  test('unrounded visual duration ratios contribute to overall score', () {
    final text = [
      ...List.filled(7, 'kuan'),
      ...List.filled(191, 'speech'),
    ].join(' ');
    final s = makeSession(
      transcript: text,
      duration: const Duration(seconds: 90),
      goodUs: 35000000,
      poseUs: 40000000,
      facingUs: 37000000,
      faceUs: 40000000,
    );
    expect(s.performanceScoring.pace.score, closeTo(94.2857142857, 1e-9));
    expect(s.performanceScoring.fillers.score, closeTo(76.6666666667, 1e-9));
    expect(s.performanceScoring.posture.score, 87.5);
    expect(s.performanceScoring.cameraFacing.score, 92.5);
    expect(s.provisionalOverallScore, closeTo(86.9464285714, 1e-9));
    expect(s.provisionalOverallScore!.toStringAsFixed(2), '86.95');
    expect(s.validatedOverallScore, isNull);
  });

  test(
    'unavailable, disabled, inconsistent, old, and prototype data remain unavailable',
    () {
      for (final s in [
        makeSession(monitorPace: false),
        makeSession(monitorFillers: false),
        makeSession(monitorPosture: false),
        makeSession(monitorCamera: false),
        makeSession(transcript: ''),
        makeSession(transcript: '...'),
        makeSession(duration: Duration.zero),
        makeSession(duration: const Duration(seconds: -1)),
        makeSession(poseUs: null),
        makeSession(faceUs: null),
        makeSession(goodUs: -1),
        makeSession(goodUs: 51000000),
        makeSession(poseUs: 2000000, goodUs: 1000000),
        makeSession(faceUs: 2000000, facingUs: 1000000),
        makeSession(facingUs: 61000000),
        makeSession(poseUs: 61000000),
        makeSession(faceUs: 61000000),
        makeSession(pacePolicy: null),
        makeSession(fillerPolicy: null),
        makeSession(overallPolicy: null),
        makeSession(overallPolicy: 'unknown'),
        makeSession(storeOverall: false),
        makeSession(overrideOverall: 55),
        makeSession(overrideOverall: -1),
        makeSession(overrideOverall: 101),
        makeSession(overrideOverall: double.nan),
        makeSession(overrideOverall: double.infinity),
        makeSession(prototype: true),
      ]) {
        expect(s.provisionalOverallScore, isNull);
      }
      expect(
        PerformanceScoring.preciseVisualScore(
          numeratorMicroseconds: 0,
          denominatorMicroseconds: 3000000,
          duration: const Duration(seconds: 3),
          minimumValidDuration: const Duration(seconds: 3),
        ),
        0,
      );
      expect(
        PerformanceScoring.preciseVisualScore(
          numeratorMicroseconds: 0,
          denominatorMicroseconds: 0,
          duration: const Duration(seconds: 3),
          minimumValidDuration: const Duration(seconds: 3),
        ),
        isNull,
      );
    },
  );

  test('valid zero-valued measured components remain available', () {
    final text = [
      ...List.filled(20, 'kuan'),
      ...List.filled(120, 'speech'),
    ].join(' ');
    final s = makeSession(transcript: text, goodUs: 0, facingUs: 0);
    expect(s.performanceScoring.pace.score, 100);
    expect(s.performanceScoring.fillers.score, 0);
    expect(s.performanceScoring.posture.score, 0);
    expect(s.performanceScoring.cameraFacing.score, 0);
    expect(s.provisionalOverallScore, 25);
  });

  test(
    'a different coverage policy cannot claim the standard overall policy',
    () {
      final s = makeSession(ownerUserId: 'demo-user');
      final summary = PerformanceScoring.evaluate(
        pace: s.speakingPace,
        fillers: s.fillerAnalysis,
        sessionDuration: s.duration,
        monitorPace: true,
        monitorFillers: true,
        monitorPosture: true,
        monitorCameraFacing: true,
        isDemo: false,
        proportionalPaceScore: s.proportionalPaceScore,
        paceScoringPolicyId: s.paceScoringPolicyId,
        numericalFillerScore: s.numericalFillerScore,
        fillerScoringPolicyId: s.fillerScoringPolicyId,
        storedFillerCounts: s.fillerCounts,
        posturePercentage: s.postureScore,
        goodPostureSeconds: s.goodPostureSeconds,
        validPostureSeconds: s.validPostureSeconds,
        cameraFacingPercentage: s.attentionScore,
        cameraFacingSeconds: s.cameraFacingSeconds,
        validFaceMilliseconds: s.validFaceAnalysisMilliseconds,
        postureAcceptableMicroseconds: s.postureAcceptableMicroseconds,
        postureValidMicroseconds: s.postureValidMicroseconds,
        cameraFacingMicroseconds: s.cameraFacingMicroseconds,
        cameraValidMicroseconds: s.cameraValidMicroseconds,
        numericalOverallScore: s.numericalOverallScore,
        overallScoringPolicyId: s.overallScoringPolicyId,
        policy: const PerformanceScoringPolicy(minimumValidPostureSeconds: 2),
      );
      expect(summary.candidateOverall, isNull);
      expect(summary.overall.score, isNull);
    },
  );

  test(
    'subsecond duration evidence is not rebuilt from rounded percentages',
    () {
      final s = makeSession(
        goodUs: 35000123,
        poseUs: 40000456,
        facingUs: 37000321,
        faceUs: 40000654,
      );
      expect(
        s.performanceScoring.posture.score,
        closeTo(100.0 * 35000123 / 40000456, 1e-10),
      );
      expect(
        s.performanceScoring.cameraFacing.score,
        closeTo(100.0 * 37000321 / 40000654, 1e-10),
      );
      final expected =
          25 +
          25.5 +
          .25 * (100.0 * 35000123 / 40000456) +
          .20 * (100.0 * 37000321 / 40000654);
      expect(s.provisionalOverallScore, closeTo(expected, 1e-10));
    },
  );

  testWidgets(
    'individual report screens display the result while demo ranking stays disabled',
    (tester) async {
      final s = makeSession(ownerUserId: 'demo-user');
      expect(s.provisionalOverallScore, 92.5);
      final group = TopicAttemptTracking.groupSessions([
        s,
        makeSession(id: 'second', ownerUserId: 'demo-user'),
      ], userId: 'demo-user').single;
      expect(group.rankedAttempts, isEmpty);
      expect(group.bestAttempt, isNull);
      final state = AppState()..setCurrentReport(s);
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: const MaterialApp(home: ReportScreen()),
        ),
      );
      await tester.pump();
      expect(find.text('92.50'), findsOneWidget);
      expect(find.text('92.50 / 100'), findsOneWidget);
      await tester.pumpWidget(
        AppStateScope(
          notifier: state,
          child: MaterialApp(home: SessionDetailsScreen(session: s)),
        ),
      );
      await tester.pump();
      expect(find.text('92.50'), findsOneWidget);
      expect(find.text('92.50 / 100'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Hive reopen preserves precision, provenance, user isolation, and no backfill',
    () async {
      final dir = await Directory.systemTemp.createTemp('speaksync-4d1-');
      var repo = HiveRepository();
      try {
        await repo.initializeStorage(storagePath: dir.path);
        for (final id in ['uid-a', 'uid-b']) {
          await repo.saveUserProfile(
            User(
              userId: id,
              firstName: 'Test',
              lastName: 'User',
              email: '$id@example.test',
              createdAt: DateTime(2026),
            ),
          );
        }
        final text = [
          ...List.filled(7, 'kuan'),
          ...List.filled(191, 'speech'),
        ].join(' ');
        final s = makeSession(
          transcript: text,
          duration: const Duration(seconds: 90),
          goodUs: 35000123,
          poseUs: 40000456,
          facingUs: 37000321,
          faceUs: 40000654,
        );
        final old = makeSession(id: 'old-session', storeOverall: false);
        await repo.saveCompletedRehearsal(practiceSession: s, userId: 'uid-a');
        await repo.saveCompletedRehearsal(
          practiceSession: old,
          userId: 'uid-a',
        );
        await repo.saveCompletedRehearsal(
          practiceSession: makeSession(id: 'other'),
          userId: 'uid-b',
        );
        await expectLater(
          repo.saveCompletedRehearsal(
            practiceSession: makeSession(id: 'invalid', overrideOverall: 23),
            userId: 'uid-a',
          ),
          throwsA(isA<StorageException>()),
        );
        await Hive.close();
        repo = HiveRepository();
        await repo.initializeStorage(storagePath: dir.path);
        final restored = repo
            .getPracticeSessions('uid-a')
            .singleWhere((x) => x.id == s.id);
        expect(
          restored.provisionalOverallScore,
          closeTo(s.provisionalOverallScore!, 1e-12),
        );
        expect(
          restored.overallScoringPolicyId,
          PerformanceScoringPolicy.overallId,
        );
        expect(restored.postureAcceptableMicroseconds, 35000123);
        expect(restored.postureValidMicroseconds, 40000456);
        expect(restored.cameraFacingMicroseconds, 37000321);
        expect(restored.cameraValidMicroseconds, 40000654);
        expect(
          repo
              .getPracticeSessions('uid-a')
              .singleWhere((x) => x.id == old.id)
              .provisionalOverallScore,
          isNull,
        );
        expect(repo.getPracticeSessions('uid-b').single.id, 'other');
        expect(
          repo.getPracticeSessions('uid-a').any((x) => x.id == 'other'),
          isFalse,
        );
        expect(restored.validatedOverallScore, isNull);
      } finally {
        await Hive.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
