import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/models/performance_report.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/models/user_model.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/services/filler_analysis.dart';
import 'package:speaksync_prototype/services/performance_scoring.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';
import 'package:speaksync_prototype/widgets/performance_scoring_panel.dart';

PracticeSession session({
  String id = 'session-filler-test',
  String? text = 'hello kuan kuan kuan world',
  Duration duration = const Duration(seconds: 90),
  bool enabled = true,
  bool score = true,
  String? policy = PerformanceScoringPolicy.fillerId,
  Map<String, int>? counts,
  double? overrideScore,
}) {
  final analysis = FillerAnalysis.fromTranscript(text, duration);
  return PracticeSession(
    id: id,
    title: 'Practice',
    speechType: 'Impromptu',
    languageMode: 'Mixed',
    dateTime: DateTime(2026),
    duration: duration,
    overallScore: null,
    paceScore: null,
    fillerScore: null,
    postureScore: null,
    attentionScore: null,
    fillerCounts: counts ?? analysis.counts,
    coachingTips: const [],
    textTranscript: text,
    monitorFillers: enabled,
    numericalFillerScore: score
        ? overrideScore ??
              PerformanceScoring.finalFillerScore(
                analysis,
                duration,
                enabled: enabled,
              )
        : null,
    fillerScoringPolicyId: score ? policy : null,
    isPrototypeData: false,
  );
}

void main() {
  test('Equation 5 and frequency categories match all requested cases', () {
    const cases = <(double, String, String)>[
      (0, 'Very Low', '100.00'),
      (.5, 'Very Low', '97.50'),
      (1, 'Very Low', '95.00'),
      (1.99, 'Very Low', '90.05'),
      (2, 'Low', '90.00'),
      (3, 'Low', '85.00'),
      (4, 'Low', '80.00'),
      (5.99, 'Low', '70.05'),
      (6, 'Elevated', '70.00'),
      (8, 'Elevated', '60.00'),
      (10, 'Elevated', '50.00'),
      (11.99, 'Elevated', '40.05'),
      (12, 'High', '40.00'),
      (15, 'High', '25.00'),
      (19.99, 'High', '0.05'),
      (20, 'High', '0.00'),
      (25, 'High', '0.00'),
      (100, 'High', '0.00'),
    ];
    for (final (rate, category, formatted) in cases) {
      final count = (rate * 100).round();
      final transcript = ['speech', ...List.filled(count, 'kuan')].join(' ');
      final analysis = FillerAnalysis.fromTranscript(
        transcript,
        const Duration(minutes: 100),
      );
      expect(analysis.perMinute, closeTo(rate, 1e-10));
      expect(analysis.classification, category, reason: '$rate FPM');
      final actual = PerformanceScoring.boundedFillerScore(rate)!;
      expect(actual, closeTo((100 - 5 * rate).clamp(0, 100), 1e-10));
      expect(actual.toStringAsFixed(2), formatted, reason: '$rate FPM');
      expect(
        PerformanceScoring.finalFillerScore(
          analysis,
          analysis.duration,
          enabled: true,
        ),
        closeTo(actual, 1e-10),
      );
    }
  });

  test('actual duration and every repeated occurrence determine the score', () {
    const cases = <(int, int, double, double)>[
      (0, 60, 0, 100),
      (3, 60, 3, 85),
      (6, 120, 3, 85),
      (5, 30, 10, 50),
      (1, 90, 2 / 3, 100 - 10 / 3),
      (7, 90, 14 / 3, 100 - 70 / 3),
      (3, 75, 2.4, 88),
      (10, 30, 20, 0),
      (25, 60, 25, 0),
    ];
    for (final (count, seconds, rate, score) in cases) {
      final analysis = FillerAnalysis.fromTranscript(
        ['speech', ...List.filled(count, 'kuan')].join(' '),
        Duration(seconds: seconds),
      );
      expect(analysis.total, count);
      expect(analysis.perMinute, closeTo(rate, 1e-10));
      expect(
        PerformanceScoring.finalFillerScore(
          analysis,
          analysis.duration,
          enabled: true,
        ),
        closeTo(score, 1e-10),
      );
    }
  });

  test(
    'missing, inconsistent and invalid inputs are not valid zero scores',
    () {
      for (final invalid in <double?>[
        null,
        -1,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(PerformanceScoring.boundedFillerScore(invalid), isNull);
      }
      for (final text in <String?>[null, '', '... !!!']) {
        final a = FillerAnalysis.fromTranscript(
          text,
          const Duration(seconds: 60),
        );
        expect(
          PerformanceScoring.finalFillerScore(a, a.duration, enabled: true),
          isNull,
        );
      }
      for (final duration in [Duration.zero, const Duration(seconds: -1)]) {
        final a = FillerAnalysis.fromTranscript('speech', duration);
        expect(
          PerformanceScoring.finalFillerScore(a, duration, enabled: true),
          isNull,
        );
      }
      final valid = FillerAnalysis.fromTranscript(
        'speech',
        const Duration(seconds: 60),
      );
      expect(
        PerformanceScoring.finalFillerScore(
          valid,
          valid.duration,
          enabled: false,
        ),
        isNull,
      );
      expect(
        PerformanceScoring.finalFillerScore(
          valid,
          const Duration(seconds: 61),
          enabled: true,
        ),
        isNull,
      );
      expect(
        PerformanceScoring.finalFillerScore(
          valid,
          valid.duration,
          enabled: true,
        ),
        100,
      );
      expect(session(enabled: false).performanceScoring.fillers.score, isNull);
      expect(session(score: false).performanceScoring.fillers.score, isNull);
      expect(session(policy: null).performanceScoring.fillers.score, isNull);
      expect(
        session(policy: 'unknown').performanceScoring.fillers.score,
        isNull,
      );
      expect(
        session(counts: const {'kuan': -1}).performanceScoring.fillers.score,
        isNull,
      );
      expect(
        session(counts: const {}).performanceScoring.fillers.score,
        isNull,
      );
      expect(
        session(overrideScore: 17).performanceScoring.fillers.score,
        isNull,
      );
      expect(
        session(
          text: List.filled(20, 'kuan').join(' '),
          duration: const Duration(minutes: 1),
        ).performanceScoring.fillers.score,
        0,
      );
    },
  );

  testWidgets('report shows measured score while overall stays unavailable', (
    tester,
  ) async {
    final s = session();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProvisionalScoringPanel(summary: s.performanceScoring),
          ),
        ),
      ),
    );
    expect(find.text('Filler-Word Score'), findsOneWidget);
    expect(find.text('90.00 / 100'), findsOneWidget);
    expect(s.performanceScoring.overall.score, isNull);
    expect(s.validatedOverallScore, isNull);
  });

  testWidgets('completed report and saved-details screen show the same score', (
    tester,
  ) async {
    final s = session();
    final state = AppState()..setCurrentReport(s);
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: const MaterialApp(home: ReportScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('Performance Scores'), findsOneWidget);
    expect(find.text('How scores are calculated'), findsOneWidget);
    expect(find.text('90.00 / 100'), findsOneWidget);
    expect(find.text('2.00'), findsOneWidget);
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: MaterialApp(home: SessionDetailsScreen(session: s)),
      ),
    );
    await tester.pump();
    expect(find.text('Performance Scores'), findsOneWidget);
    expect(find.text('How scores are calculated'), findsOneWidget);
    expect(find.text('90.00 / 100'), findsOneWidget);
    expect(find.text('2.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'scores and policies survive Hive restart, UID isolation, and never backfill',
    () async {
      final dir = await Directory.systemTemp.createTemp('speaksync-4c-');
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
        final a = session(
          text: 'speech kuan',
          duration: const Duration(seconds: 90),
        );
        final b = session(
          id: 'session-b',
          text: 'speech',
          duration: const Duration(seconds: 60),
        );
        final zero = session(
          id: 'session-zero',
          text: List.filled(20, 'kuan').join(' '),
          duration: const Duration(seconds: 60),
        );
        final legacy = session(id: 'session-old', score: false);
        expect(
          await repo.saveCompletedRehearsal(
            practiceSession: a,
            userId: 'uid-a',
          ),
          isTrue,
        );
        expect(
          await repo.saveCompletedRehearsal(
            practiceSession: b,
            userId: 'uid-b',
          ),
          isTrue,
        );
        expect(
          await repo.saveCompletedRehearsal(
            practiceSession: zero,
            userId: 'uid-b',
          ),
          isTrue,
        );
        expect(
          await repo.saveCompletedRehearsal(
            practiceSession: legacy,
            userId: 'uid-a',
          ),
          isTrue,
        );
        final saved = repo.getPerformanceReportBySessionId(a.id)!;
        expect(saved.numericalFillerScore, closeTo(100 - 10 / 3, 1e-10));
        expect(saved.fillerScoringPolicyId, PerformanceScoringPolicy.fillerId);
        expect(saved.fillerScore, isNull);
        final invalid = PerformanceReport(
          reportId: saved.reportId,
          sessionId: saved.sessionId,
          totalWords: saved.totalWords,
          wordsPerMinute: saved.wordsPerMinute,
          paceScore: null,
          fillerScore: null,
          goodPostureSeconds: null,
          postureScore: null,
          cameraFacingSeconds: null,
          cameraScore: null,
          overallScore: null,
          coachingTips: const [],
          textTranscript: saved.textTranscript,
          createdAt: saved.createdAt,
          fillerCounts: const {'kuan': -1},
          recommendedPosture: '',
          isPrototypeData: false,
          numericalFillerScore: saved.numericalFillerScore,
          fillerScoringPolicyId: PerformanceScoringPolicy.fillerId,
        );
        await expectLater(
          repo.savePerformanceReport(invalid),
          throwsA(isA<StorageException>()),
        );
        await Hive.close();
        repo = HiveRepository();
        await repo.initializeStorage(storagePath: dir.path);
        final aSessions = repo.getPracticeSessions('uid-a');
        final loaded = aSessions.singleWhere((s) => s.id == a.id);
        expect(
          loaded.performanceScoring.fillers.score,
          closeTo(100 - 10 / 3, 1e-10),
        );
        expect(loaded.fillerScoringPolicyId, PerformanceScoringPolicy.fillerId);
        expect(
          aSessions
              .singleWhere((s) => s.id == legacy.id)
              .performanceScoring
              .fillers
              .score,
          isNull,
        );
        expect(
          repo
              .getPracticeSessions('uid-b')
              .singleWhere((s) => s.id == b.id)
              .performanceScoring
              .fillers
              .score,
          100,
        );
        expect(
          repo
              .getPracticeSessions('uid-b')
              .singleWhere((s) => s.id == zero.id)
              .performanceScoring
              .fillers
              .score,
          0,
        );
        expect(aSessions.any((s) => s.id == b.id), isFalse);
        expect(loaded.performanceScoring.overall.score, isNull);
      } finally {
        await Hive.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
