import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/services/filler_analysis.dart';
import 'package:speaksync_prototype/services/performance_scoring.dart';
import 'package:speaksync_prototype/services/speaking_pace.dart';
import 'package:speaksync_prototype/widgets/performance_scoring_panel.dart';

String _words(int count, {int fillers = 0}) => [
  ...List<String>.filled(fillers, 'kuan'),
  ...List<String>.filled(count - fillers, 'speech'),
].join(' ');

PerformanceScoringSummary _summary({
  Duration duration = const Duration(minutes: 1),
  String? transcript,
  bool monitorPace = true,
  bool monitorFillers = true,
  bool monitorPosture = true,
  bool monitorCamera = true,
  int? posture = 80,
  int? goodPostureSeconds = 48,
  int? validPostureSeconds = 60,
  int? camera = 75,
  int? cameraFacingSeconds = 45,
  int? validFaceMilliseconds = 60000,
  bool demo = false,
  bool includePaceScore = true,
  bool transcriptUnavailable = false,
}) {
  final text = transcriptUnavailable
      ? null
      : transcript ?? _words(140, fillers: 2);
  final pace = SpeakingPace.fromTranscript(text, duration);
  return PerformanceScoring.evaluate(
    pace: pace,
    fillers: FillerAnalysis.fromTranscript(text, duration),
    sessionDuration: duration,
    monitorPace: monitorPace,
    monitorFillers: monitorFillers,
    monitorPosture: monitorPosture,
    monitorCameraFacing: monitorCamera,
    isDemo: demo,
    proportionalPaceScore: includePaceScore
        ? PerformanceScoring.proportionalPaceScore(pace.wordsPerMinute)
        : null,
    posturePercentage: posture,
    goodPostureSeconds: goodPostureSeconds,
    validPostureSeconds: validPostureSeconds,
    cameraFacingPercentage: camera,
    cameraFacingSeconds: cameraFacingSeconds,
    validFaceMilliseconds: validFaceMilliseconds,
  );
}

void main() {
  test('P1 is available while unresolved filler and overall remain absent', () {
    final summary = _summary();

    expect(summary.pace.score, 100);
    expect(summary.pace.measurement, contains('140.0 WPM'));
    expect(summary.pace.unavailableReason, isNull);
    expect(summary.fillers.score, isNull);
    expect(summary.fillers.measurement, contains('2 detected'));
    expect(summary.fillers.unavailableReason, contains('researcher approval'));
    expect(summary.posture.score, 80);
    expect(summary.cameraFacing.score, 75);
    expect(summary.overall.score, isNull);
    expect(
      summary.overall.unavailableReason,
      contains('never treated as zero'),
    );
  });

  test('P1 numerical examples use unrounded proportional values', () {
    const cases = <(double, double)>[
      (60, 50),
      (80, 66.66666666666667),
      (100, 83.33333333333334),
      (120, 100),
      (140, 100),
      (160, 100),
      (180, 88.88888888888889),
      (200, 80),
      (240, 66.66666666666667),
      (320, 50),
    ];
    for (final entry in cases) {
      expect(
        PerformanceScoring.proportionalPaceScore(entry.$1),
        closeTo(entry.$2, 1e-10),
        reason: '${entry.$1} WPM',
      );
    }
  });

  test('P1 boundaries agree with final pace classifications', () {
    for (final entry in <(double, double, String)>[
      (119.99, 100 * (119.99 / 120), 'Slow'),
      (120, 100, 'Target / Effective'),
      (120.0000001, 100, 'Target / Effective'),
      (159.9999999, 100, 'Target / Effective'),
      (160, 100, 'Target / Effective'),
      (160.01, 100 * (160 / 160.01), 'Fast'),
      (.01, 100 * (.01 / 120), 'Slow'),
      (1000000, 100 * (160 / 1000000), 'Fast'),
    ]) {
      expect(
        PerformanceScoring.proportionalPaceScore(entry.$1),
        closeTo(entry.$2, 1e-10),
      );
      expect(SpeakingPace.classifyWordsPerMinute(entry.$1), entry.$3);
    }
  });

  test('P1 rejects zero, negative, missing, and non-finite rates', () {
    for (final value in <double?>[
      null,
      0,
      -1,
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ]) {
      expect(PerformanceScoring.proportionalPaceScore(value), isNull);
      expect(SpeakingPace.classifyWordsPerMinute(value), 'Not available');
    }
  });

  test(
    'failed transcription and unusable recording data keep P1 unavailable',
    () {
      for (final summary in [
        _summary(transcriptUnavailable: true),
        _summary(transcript: ''),
        _summary(transcript: '... !!! —'),
        _summary(duration: Duration.zero),
        _summary(duration: const Duration(seconds: -1)),
      ]) {
        expect(summary.pace.score, isNull);
        expect(summary.pace.measurement, 'Not available');
        expect(summary.overall.score, isNull);
      }
    },
  );

  test('missing stored P1 keeps legacy and incomplete records unavailable', () {
    final summary = _summary(includePaceScore: false);
    expect(summary.pace.score, isNull);
    expect(summary.pace.unavailableReason, contains('Legacy records'));
    expect(summary.overall.score, isNull);
  });

  test('documented visual category boundaries are gap-free', () {
    expect(PerformanceScoring.visualCategory(0), 'Poor');
    expect(PerformanceScoring.visualCategory(49.99), 'Poor');
    expect(PerformanceScoring.visualCategory(50), 'Needs Improvement');
    expect(PerformanceScoring.visualCategory(69.99), 'Needs Improvement');
    expect(PerformanceScoring.visualCategory(70), 'Good');
    expect(PerformanceScoring.visualCategory(89.99), 'Good');
    expect(PerformanceScoring.visualCategory(90), 'Excellent');
    expect(PerformanceScoring.visualCategory(100), 'Excellent');
    expect(PerformanceScoring.visualCategory(-.01), isNull);
    expect(PerformanceScoring.visualCategory(100.01), isNull);
    expect(PerformanceScoring.visualCategory(double.nan), isNull);
  });

  test('overall uses exact fixed weights only for a complete valid set', () {
    expect(
      PerformanceScoring.weightedOverall(
        pace: 90,
        fillers: 76,
        posture: 80,
        cameraFacing: 85,
      ),
      closeTo(82.3, .000001),
    );
    expect(
      PerformanceScoring.weightedOverall(
        pace: null,
        fillers: 76,
        posture: 80,
        cameraFacing: 85,
      ),
      isNull,
    );
    expect(
      PerformanceScoring.weightedOverall(
        pace: 101,
        fillers: 76,
        posture: 80,
        cameraFacing: 85,
      ),
      isNull,
    );
  });

  test('zero duration makes every component and overall unavailable', () {
    final summary = _summary(
      duration: Duration.zero,
      posture: 0,
      goodPostureSeconds: 0,
      validPostureSeconds: 0,
      camera: 0,
      cameraFacingSeconds: 0,
      validFaceMilliseconds: 0,
    );

    expect(summary.components.every((result) => !result.isAvailable), isTrue);
    expect(summary.overall.score, isNull);
    expect(summary.pace.unavailableReason, contains('duration'));
  });

  test('disabled monitors remain unavailable rather than zero', () {
    final summary = _summary(
      monitorPace: false,
      monitorFillers: false,
      monitorPosture: false,
      monitorCamera: false,
    );

    expect(summary.components.every((result) => result.score == null), isTrue);
    expect(
      summary.components.every(
        (result) => result.unavailableReason!.contains('disabled'),
      ),
      isTrue,
    );
  });

  test('incomplete and inconsistent visual evidence is unavailable', () {
    final insufficient = _summary(
      posture: 100,
      goodPostureSeconds: 2,
      validPostureSeconds: 2,
      camera: 100,
      cameraFacingSeconds: 2,
      validFaceMilliseconds: 2000,
    );
    expect(insufficient.posture.score, isNull);
    expect(insufficient.cameraFacing.score, isNull);

    final inconsistent = _summary(
      posture: 100,
      goodPostureSeconds: 10,
      validPostureSeconds: 60,
      camera: 100,
      cameraFacingSeconds: 10,
      validFaceMilliseconds: 60000,
    );
    expect(inconsistent.posture.score, isNull);
    expect(inconsistent.cameraFacing.score, isNull);
  });

  test('legacy numeric fields do not become genuine provisional scores', () {
    final session = PracticeSession(
      id: 'legacy-score-record',
      title: 'Legacy',
      speechType: 'Impromptu',
      languageMode: 'English',
      dateTime: DateTime(2025),
      duration: const Duration(minutes: 1),
      overallScore: 100,
      paceScore: 100,
      fillerScore: 100,
      postureScore: 100,
      attentionScore: 100,
      fillerCounts: const {},
      coachingTips: const [],
      textTranscript: _words(140),
      isPrototypeData: false,
    );

    expect(session.validatedOverallScore, isNull);
    expect(session.performanceScoring.pace.score, isNull);
    expect(session.performanceScoring.fillers.score, isNull);
    expect(session.performanceScoring.posture.score, isNull);
    expect(session.performanceScoring.cameraFacing.score, isNull);
    expect(session.performanceScoring.overall.score, isNull);
  });

  testWidgets('panel explains available and unavailable provisional scores', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProvisionalScoringPanel(summary: _summary()),
          ),
        ),
      ),
    );

    expect(find.text('Speaking Pace Score'), findsOneWidget);
    expect(find.text('Filler-Word Score'), findsOneWidget);
    expect(find.text('Posture Score'), findsOneWidget);
    expect(find.text('Camera-Facing Score'), findsOneWidget);
    expect(find.text('Overall Score'), findsOneWidget);
    expect(find.text('Not available'), findsNWidgets(2));
    expect(find.text('100.00 / 100'), findsOneWidget);
    expect(find.text('80.00 / 100'), findsOneWidget);
    expect(find.text('75.00 / 100'), findsOneWidget);
    expect(
      find.textContaining('not yet academically validated'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
