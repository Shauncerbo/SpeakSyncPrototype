import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:speaksync_prototype/data/dummy_data.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/models/practice_settings.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/screens/progress_screens.dart';
import 'package:speaksync_prototype/services/camera_framing.dart';
import 'package:speaksync_prototype/services/camera_framing_summary.dart';
import 'package:speaksync_prototype/state/app_state.dart';
import 'package:speaksync_prototype/storage/hive_repository.dart';
import 'package:speaksync_prototype/widgets/coaching_tips_panel.dart';

PracticeSession session({
  String id = 'session-coaching',
  int words = 140,
  String? transcript,
  bool hasTranscript = true,
  Duration duration = const Duration(minutes: 1),
  int? posture,
  int? validPose,
  int? attention,
  int? validFace,
  Map<String, int>? framing,
  bool monitoring = true,
  bool prototype = true,
}) => PracticeSession(
  id: id,
  title: 'Measured speech',
  speechType: 'Impromptu',
  languageMode: 'Mixed Language',
  dateTime: DateTime(2026, 10, 15),
  duration: duration,
  overallScore: 99,
  paceScore: 99,
  fillerScore: 99,
  postureScore: posture,
  validPostureSeconds: validPose,
  goodPostureSeconds: posture == null
      ? null
      : ((validPose ?? 0) * posture / 100).floor(),
  attentionScore: attention,
  validFaceAnalysisMilliseconds: validFace,
  cameraFacingSeconds: attention == null
      ? null
      : ((validFace ?? 0) * attention / 100000).floor(),
  cameraFramingMilliseconds: framing,
  monitorPace: monitoring,
  monitorFillers: monitoring,
  monitorBodyLanguage: monitoring,
  monitorCameraAttention: monitoring,
  textTranscript: hasTranscript
      ? transcript ?? List.filled(words, 'word').join(' ')
      : null,
  fillerCounts: const {'simulated': 999},
  coachingTips: const ['Perfect eye contact and a perfect score!'],
  recommendedPosture: 'Fixed legacy recommendation',
  isPrototypeData: prototype,
);

void main() {
  for (final entry in {139: 'Slow', 171: 'Fast'}.entries) {
    test(
      '${entry.key} final words per minute generates ${entry.value} coaching',
      () {
        final value = session(words: entry.key);
        final tip = value.measuredCoachingTips.first;
        expect(tip, contains('${entry.key}.0 WPM'));
        expect(tip, contains(entry.value));
        expect(tip, isNot(contains('99')));
      },
    );
  }

  for (final words in [140, 170]) {
    test('$words WPM in the target range needs no corrective pace tip', () {
      final value = session(words: words);
      expect(
        value.measuredCoachingTips.any(
          (tip) => tip.startsWith('Speaking pace:'),
        ),
        isFalse,
      );
    });
  }

  test(
    'target pace uses final transcript without creating corrective coaching',
    () {
      final value = session(words: 280, duration: const Duration(minutes: 2));
      expect(value.speakingPace.wordsPerMinute, 140);
      expect(value.measuredCoachingTips, isEmpty);
      expect(
        value.measuredCoachingTips.join(' '),
        isNot(contains('simulated')),
      );
    },
  );
  test('zero detected fillers creates no filler coaching tip', () {
    final value = session(transcript: 'we practice clearly today');
    expect(value.fillerAnalysis.total, 0);
    expect(
      value.measuredCoachingTips.any((tip) => tip.startsWith('Filler words:')),
      isFalse,
    );
  });

  for (final entry in {
    1: 'Very Low',
    2: 'Low',
    5: 'Low',
    6: 'Elevated',
    11: 'Elevated',
    12: 'High',
  }.entries) {
    test('${entry.key} filler matches per minute uses ${entry.value}', () {
      final value = session(
        transcript: ['hello', ...List.filled(entry.key, "ku'an")].join(' '),
      );
      final tip = value.measuredCoachingTips.firstWhere(
        (tip) => tip.startsWith('Filler words:'),
      );
      expect(tip, contains('${entry.key} detected dictionary matches'));
      expect(tip, contains('${entry.key}.0 per minute (${entry.value})'));
      expect(tip, contains('meaningful in context'));
    });
  }
  test(
    'fractional filler bands remain documented continuous bands, not rounded',
    () {
      final value = session(
        transcript: 'kuan hello',
        duration: const Duration(seconds: 40),
      );
      expect(value.fillerAnalysis.perMinute, 1.5);
      expect(
        value.measuredCoachingTips.join(' '),
        contains('1.5 per minute (Very Low)'),
      );
    },
  );
  test('frequent expressions ranked by actual transcript occurrences', () {
    final value = session(transcript: 'kuan kuan kuan ano ano kasi word');
    expect(
      value.measuredCoachingTips.join(' '),
      contains('kuan (3), ano (2), kasi (1)'),
    );
    expect(value.measuredCoachingTips.join(' '), contains('calm pause'));
  });
  for (final duration in [Duration.zero, const Duration(seconds: -1)]) {
    test('$duration never invents pace or filler frequency', () {
      final value = session(
        transcript: 'kuan we have words',
        duration: duration,
      );
      expect(
        value.measuredCoachingTips.any(
          (tip) => tip.startsWith('Speaking pace:'),
        ),
        isFalse,
      );
      final filler = value.measuredCoachingTips.single;
      expect(filler, contains('1 detected dictionary matches'));
      expect(filler, contains('Frequency is unavailable'));
      expect(filler, isNot(contains('Very Low')));
    });
  }
  test('missing transcript creates no corrective speech coaching', () {
    final value = session(hasTranscript: false);
    expect(value.measuredCoachingTips, isEmpty);
    expect(value.measuredCoachingTips.join(' '), isNot(contains('perfect')));
  });

  test('satisfactory measurements do not create corrective tips', () {
    final value = session(
      words: 140,
      posture: 100,
      validPose: 30,
      attention: 100,
      validFace: 10000,
      framing: const {'proper': 10000},
    );

    expect(value.fillerAnalysis.total, 0);
    expect(value.measuredCoachingTips, isEmpty);
  });

  test('each genuine measured issue creates only its relevant tip', () {
    final value = session(
      transcript: 'kuan one two three four five',
      posture: 80,
      validPose: 30,
      attention: 75,
      validFace: 10000,
      framing: const {'proper': 8000, 'tooClose': 2000},
    );
    final tips = value.measuredCoachingTips;

    expect(tips.where((tip) => tip.startsWith('Speaking pace:')), hasLength(1));
    expect(tips.where((tip) => tip.startsWith('Filler words:')), hasLength(1));
    expect(
      tips.where((tip) => tip.startsWith('Upper-body posture:')),
      hasLength(1),
    );
    expect(
      tips.where((tip) => tip.startsWith('Camera framing:')),
      hasLength(1),
    );
    expect(
      tips.where((tip) => tip.startsWith('Estimated camera-facing')),
      hasLength(1),
    );
  });

  testWidgets('report handles an empty corrective-tip list safely', (
    tester,
  ) async {
    final value = session(
      words: 140,
      posture: 100,
      validPose: 30,
      attention: 100,
      validFace: 10000,
      framing: const {'proper': 10000},
    );
    final state = AppState()..setCurrentReport(value);
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: const MaterialApp(home: ReportScreen()),
      ),
    );

    expect(find.byType(CoachingTipsPanel), findsOneWidget);
    expect(
      find.text('Measurement unavailable for this rehearsal.'),
      findsNWidgets(4),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'coaching shows real classifications and positive or actionable advice',
    (tester) async {
      final value = session(
        words: 140,
        posture: 100,
        validPose: 30,
        attention: 50,
        validFace: 10000,
        prototype: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CoachingTipsPanel(session: value),
            ),
          ),
        ),
      );
      expect(find.text('Speaking Pace'), findsOneWidget);
      expect(find.text('Filler Words'), findsOneWidget);
      expect(find.text('Posture'), findsOneWidget);
      expect(find.text('Camera-Facing'), findsOneWidget);
      expect(
        find.textContaining('140.0 WPM · Target / Effective'),
        findsOneWidget,
      );
      expect(
        find.textContaining('0.00 fillers/min · Very Low'),
        findsOneWidget,
      );
      expect(
        find.textContaining('100.00% acceptable · Excellent'),
        findsOneWidget,
      );
      expect(
        find.textContaining('50.00% facing · Needs Improvement'),
        findsOneWidget,
      );
      expect(find.textContaining('Try facing the camera'), findsOneWidget);
      expect(
        find.textContaining('Your pace was in the target range'),
        findsOneWidget,
      );
      expect(find.textContaining('not eye contact'), findsNothing);
      await tester.ensureVisible(find.text('About these tips'));
      await tester.tap(find.text('About these tips'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not eye contact'), findsOneWidget);
    },
  );

  testWidgets('missing and disabled measurements never receive judgments', (
    tester,
  ) async {
    final value = session(monitoring: false, prototype: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: CoachingTipsPanel(session: value)),
        ),
      ),
    );
    expect(
      find.text('Measurement unavailable for this rehearsal.'),
      findsNWidgets(4),
    );
    expect(find.textContaining('Keep it up'), findsNothing);
  });
  test('measured zero posture receives advice, missing landmarks do not', () {
    expect(
      session(posture: 0, validPose: 50).measuredCoachingTips.join(' '),
      contains('Some valid pose samples needed adjustment'),
    );
    for (final seconds in <int?>[null, 0, 2]) {
      final value = session(posture: 0, validPose: seconds);
      expect(
        value.postureCoachingRecommendation,
        contains('Missing landmarks are not poor posture'),
      );
      expect(
        value.postureCoachingRecommendation,
        isNot(contains('needed adjustment')),
      );
    }
  });
  test('genuine acceptable posture and unavailable legacy posture differ', () {
    expect(
      session(posture: 100, validPose: 30).postureCoachingRecommendation,
      contains('met the current posture criteria'),
    );
    expect(
      session(posture: 90).postureCoachingRecommendation,
      contains('unavailable'),
    );
  });
  test('head direction only uses sufficient genuine face coverage', () {
    final measured = session(attention: 60, validFace: 10000);
    expect(
      measured.measuredCoachingTips.join(' '),
      contains('60% of 10.0 valid analysis seconds'),
    );
    expect(
      measured.measuredCoachingTips.join(' '),
      contains('facing the camera more consistently'),
    );
    for (final milliseconds in <int?>[null, 0, 2999]) {
      final value = session(attention: 82, validFace: milliseconds);
      expect(value.measuredCoachingTips.join(' '), isNot(contains('82%')));
      expect(
        value.measuredCoachingTips.join(' '),
        isNot(contains('turned away')),
      );
    }
    expect(
      measured.measuredCoachingTips.join(' '),
      contains('not eye contact or audience engagement'),
    );
  });
  test('framing close/far suggestions are separate from head direction', () {
    final value = session(
      framing: const {'tooClose': 1500, 'tooFar': 2000, 'proper': 1000},
    );
    final tip = value.measuredCoachingTips.firstWhere(
      (tip) => tip.startsWith('Camera framing:'),
    );
    expect(tip, contains('move farther'));
    expect(tip, contains('move closer'));
    expect(tip, contains('separate from head direction'));
    expect(
      session(framing: const {'proper': 1000}).measuredCoachingTips.join(' '),
      isNot(contains('Camera framing:')),
    );
    expect(
      session(framing: const {}).measuredCoachingTips.join(' '),
      isNot(contains('Camera framing:')),
    );
  });
  test(
    'disabled monitoring and demo records do not produce performance advice',
    () {
      final value = session(
        monitoring: false,
        posture: 0,
        validPose: 50,
        attention: 0,
        validFace: 10000,
        framing: const {'tooClose': 3000},
      );
      expect(value.measuredCoachingTips, isEmpty);
      expect(value.measuredPosturePercentage, isNull);
      expect(value.measuredAttentionPercentage, isNull);
      expect(
        session(
          id: 'initial-1',
          words: 161,
          posture: 0,
          validPose: 50,
        ).measuredCoachingTips,
        isEmpty,
      );
    },
  );
  test(
    'framing aggregation excludes missing frames, long gaps and restart',
    () {
      final tracker = CameraFramingSummaryTracker(
        maximumSampleGap: const Duration(milliseconds: 700),
      );
      tracker.addFrame(CameraFramingState.tooClose, Duration.zero);
      tracker.addFrame(
        CameraFramingState.tooFar,
        const Duration(milliseconds: 500),
      );
      tracker.addFrame(CameraFramingState.proper, const Duration(seconds: 1));
      tracker.addFrame(
        CameraFramingState.unavailable,
        const Duration(milliseconds: 1500),
      );
      tracker.addFrame(CameraFramingState.proper, const Duration(seconds: 2));
      tracker.addFrame(CameraFramingState.proper, const Duration(seconds: 5));
      expect(tracker.milliseconds, {
        'tooClose': 500,
        'tooFar': 500,
        'proper': 0,
      });
      tracker.interrupt();
      expect(tracker.milliseconds['tooClose'], 500);
      tracker.reset();
      expect(tracker.milliseconds.values.every((value) => value == 0), isTrue);
    },
  );

  test('each monitoring override suppresses only its own coaching area', () {
    final value = session(
      posture: 50,
      validPose: 50,
      attention: 50,
      validFace: 10000,
      framing: const {'tooClose': 1000},
    );
    expect(
      value
          .measuredCoachingTipsFor(includePace: false)
          .any((tip) => tip.startsWith('Speaking pace:')),
      isFalse,
    );
    expect(
      value
          .measuredCoachingTipsFor(includeFillers: false)
          .any((tip) => tip.startsWith('Filler words:')),
      isFalse,
    );
    expect(
      value
          .measuredCoachingTipsFor(includePosture: false)
          .any(
            (tip) =>
                tip.startsWith('Upper-body posture:') ||
                tip.startsWith('Camera framing:'),
          ),
      isFalse,
    );
    expect(
      value
          .measuredCoachingTipsFor(includeCameraFacing: false)
          .any((tip) => tip.startsWith('Estimated camera-facing')),
      isFalse,
    );
  });

  test(
    'unavailable measurements retain enabled monitoring and coaching after saving',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'speaksync-unavailable-',
      );
      try {
        final repository = HiveRepository();
        await repository.initializeStorage(storagePath: directory.path);
        await repository.seedDemoDataOnce(
          sessions: const [],
          preferences: initialPreferences,
        );
        final value = session(hasTranscript: false);
        await repository.saveCompletedRehearsal(practiceSession: value);
        final loaded = repository.getPracticeSessions().single;
        expect(loaded.monitorCameraAttention, isTrue);
        expect(loaded.measuredCoachingTips, value.measuredCoachingTips);
        expect(loaded.measuredAttentionPercentage, isNull);
        expect(loaded.measuredPosturePercentage, isNull);
      } finally {
        await Hive.close();
        await directory.delete(recursive: true);
      }
    },
  );

  for (final enabled in [true, false]) {
    test(
      'saving/reopening retains consistent coaching with monitoring $enabled',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'speaksync-coaching-',
        );
        try {
          var repository = HiveRepository();
          await repository.initializeStorage(storagePath: directory.path);
          await repository.seedDemoDataOnce(
            sessions: const [],
            preferences: initialPreferences,
          );
          final value = session(
            transcript: 'kuan kuan we practice today',
            posture: 50,
            validPose: 40,
            attention: 60,
            validFace: 10000,
            framing: const {'tooClose': 1500, 'tooFar': 500, 'proper': 1000},
          );
          final setup = PracticeSettings(
            speechTitle: value.title,
            speechType: 'Impromptu',
            languageMode: 'Mixed Language',
            selectedDuration: '1 minute',
            monitorBodyLanguage: enabled,
            monitorCameraAttention: enabled,
            monitorFillers: enabled,
            monitorPace: enabled,
            enableLiveFeedback: false,
          );
          await repository.saveCompletedRehearsal(
            practiceSession: value,
            settings: setup,
          );
          final expected = value.measuredCoachingTipsFor(
            includePace: enabled,
            includeFillers: enabled,
            includePosture: enabled,
            includeCameraFacing: enabled,
          );
          final stored = repository.getPracticeSessions().single;
          expect(stored.coachingTips, expected);
          expect(stored.measuredCoachingTips, expected);
          expect(
            stored.cameraFramingMilliseconds,
            enabled ? value.cameraFramingMilliseconds : null,
          );
          expect(stored.textTranscript, value.textTranscript);
          expect(stored.overallScore, isNull);
          expect(stored.paceScore, isNull);
          expect(stored.fillerScore, isNull);
          await Hive.close();
          repository = HiveRepository();
          await repository.initializeStorage(storagePath: directory.path);
          final reopened = repository.getPracticeSessions().single;
          expect(reopened.measuredCoachingTips, expected);
          expect(reopened.monitorPace, enabled);
          expect(reopened.monitorFillers, enabled);
          expect(reopened.monitorBodyLanguage, enabled);
          expect(reopened.monitorCameraAttention, enabled);
        } finally {
          await Hive.close();
          await directory.delete(recursive: true);
        }
      },
    );
  }

  for (final details in [false, true]) {
    testWidgets(
      'monitoring OFF report/details never display measured verdicts ($details)',
      (tester) async {
        final value = session(
          monitoring: false,
          posture: 0,
          validPose: 50,
          attention: 0,
          validFace: 10000,
          framing: const {'tooClose': 1000},
        );
        final state = AppState()..setCurrentReport(value);
        await tester.pumpWidget(
          AppStateScope(
            notifier: state,
            child: MaterialApp(
              home: details
                  ? SessionDetailsScreen(session: value)
                  : const ReportScreen(),
            ),
          ),
        );
        expect(
          find.text('Speaking Pace: monitoring off for this rehearsal.'),
          findsOneWidget,
        );
        expect(
          find.text('Filler frequency: monitoring off for this rehearsal.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Fixed legacy recommendation'),
          findsNothing,
        );
        expect(find.textContaining('Perfect eye contact'), findsNothing);
        expect(
          find.textContaining('Some valid pose samples needed adjustment'),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
