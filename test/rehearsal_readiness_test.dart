import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speaksync_prototype/app.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/models/practice_settings.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/services/camera_framing.dart';
import 'package:speaksync_prototype/services/posture_warning_controller.dart';
import 'package:speaksync_prototype/widgets/live_feedback_overlay.dart';
import 'package:speaksync_prototype/services/internet_connectivity_service.dart';
import 'package:speaksync_prototype/services/rehearsal_audio_recorder.dart';
import 'package:speaksync_prototype/services/screen_awake_service.dart';
import 'package:speaksync_prototype/services/ambient_noise_service.dart';
import 'package:speaksync_prototype/services/groq_transcription_service.dart';
import 'package:speaksync_prototype/services/live_filler_feedback_service.dart';
import 'package:speaksync_prototype/state/app_state.dart';

class _Online implements InternetConnectivity {
  @override
  Future<bool> check() async => true;
  @override
  Stream<bool> get statusChanges => const Stream.empty();
}

class _Recorder implements RehearsalAudioRecorder {
  int starts = 0;
  int cancellations = 0;
  bool disposed = false;
  bool started = false;
  Completer<void>? startGate;
  Completer<void>? stopGate;
  Object? startError;
  int pauses = 0;
  int resumes = 0;
  int stops = 0;
  final liveAudio = StreamController<Uint8List>.broadcast();
  bool? liveChunksRequested;

  @override
  bool get hasStarted => started;
  @override
  Stream<double> get levels => Stream.value(0);
  @override
  Future<void> start({bool enableLiveChunks = false}) async {
    starts++;
    liveChunksRequested = enableLiveChunks;
    if (startError != null) throw startError!;
    await startGate?.future;
    started = true;
  }

  @override
  Stream<Uint8List> get chunks => liveAudio.stream;

  @override
  Future<void> pause() async => pauses++;

  @override
  Future<void> resume() async => resumes++;

  @override
  Future<String?> stop() async {
    stops++;
    await stopGate?.future;
    started = false;
    return null;
  }

  @override
  Future<void> deleteTemporaryFile(String? path) async {}

  @override
  Duration get chunkDuration => RehearsalAudioRecorder.defaultLiveChunkDuration;

  @override
  Future<void> cancel() async {
    cancellations++;
    started = false;
  }

  @override
  Future<void> discard() async => cancel();

  @override
  Future<void> dispose() async {
    disposed = true;
    await liveAudio.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LiveWhisper extends GroqTranscriptionService {
  _LiveWhisper(this.result) : super(apiKey: 'test-placeholder');
  final Future<String> Function() result;
  int requests = 0;

  @override
  Future<String> transcribe(String audioPath) async {
    requests++;
    return result();
  }
}

class _ScreenAwake implements ScreenAwakeController {
  int enableCalls = 0;
  int disableCalls = 0;

  @override
  Future<void> enable() async => enableCalls++;

  @override
  Future<void> disable() async => disableCalls++;
}

class _InMemoryLiveFeedback extends LiveFillerFeedbackService {
  _InMemoryLiveFeedback({
    required super.transcriber,
    super.onFiller,
    super.onPace,
    required super.chunkDuration,
  });

  @override
  void accept(Uint8List pcm) {
    unawaited(_process());
  }

  Future<void> _process() async {
    try {
      final transcript = await transcriber.transcribe('test-chunk.wav');
      handlePartialTranscript(transcript);
    } catch (_) {
      // A failed live chunk must not stop the screen timer.
    }
  }
}

class _Noise extends AmbientNoiseService {
  _Noise(this.result)
    : super(
        config: const AmbientNoiseConfig(refreshDelay: Duration(seconds: 3)),
      );
  AmbientNoiseResult result;
  int checks = 0;
  bool stopped = false;
  bool disposed = false;
  Completer<AmbientNoiseResult>? pending;
  Completer<void>? stopGate;

  @override
  Future<AmbientNoiseResult> check() async {
    checks++;
    stopped = false;
    return pending == null ? result : await pending!.future;
  }

  @override
  Future<void> stop() async {
    await stopGate?.future;
    stopped = true;
    if (pending != null && !pending!.isCompleted) {
      pending!.complete(const AmbientNoiseResult.unavailable('Interrupted'));
    }
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await stop();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  var microphoneRequests = 0;
  setUp(() {
    microphoneRequests = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, (call) async {
          if (call.method == 'requestPermissions') {
            if ((call.arguments as List).contains(
              Permission.microphone.value,
            )) {
              microphoneRequests++;
            }
            return {for (final id in call.arguments as List) id: 0};
          }
          return 0;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, null);
  });

  Future<AppState> preview(
    WidgetTester tester,
    _Recorder recorder, {
    Size size = const Size(430, 932),
    double textScale = 1,
    EdgeInsets insets = EdgeInsets.zero,
    _Noise? noise,
    bool liveFeedback = true,
    bool monitorFillers = true,
    bool monitorPace = true,
    _LiveWhisper? liveWhisper,
    bool inMemoryLiveFeedback = false,
    _ScreenAwake? screenAwake,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final state = AppState();
    state.setCurrentSetup(
      PracticeSettings(
        speechTitle: 'Readiness test',
        speechType: 'Impromptu',
        languageMode: 'Mixed Language',
        selectedDuration: '1 minute',
        monitorBodyLanguage: true,
        monitorCameraAttention: true,
        monitorFillers: monitorFillers,
        monitorPace: monitorPace,
        enableLiveFeedback: liveFeedback,
      ),
    );
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          themeMode: ThemeMode.light,
          builder: (context, child) => AppTimingScope(
            splashDuration: Duration.zero,
            internetConnectivity: _Online(),
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: lightSystemBars,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                  padding: insets,
                  viewPadding: insets,
                ),
                child: child!,
              ),
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => RehearsalScreen(
                      rehearsalClock: tester.binding.clock.stopwatch(),
                      enforceDeviceReadiness: false,
                      internetConnectivity: _Online(),
                      audioRecorder: recorder,
                      ambientNoiseService: noise,
                      liveTranscriptionService:
                          liveWhisper ?? _LiveWhisper(() async => ''),
                      screenAwakeController: screenAwake ?? _ScreenAwake(),
                      liveFeedbackFactory: inMemoryLiveFeedback
                          ? (transcriber, onFiller, onPace, chunkDuration) =>
                                _InMemoryLiveFeedback(
                                  transcriber: transcriber,
                                  onFiller: onFiller,
                                  onPace: onPace,
                                  chunkDuration: chunkDuration,
                                )
                          : null,
                    ),
                  ),
                ),
                child: const Text('Open preview'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open preview'));
    await tester.pumpAndSettle();
    return state;
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'camera route owns both system bars and restores them on $brightness',
      (tester) async {
        tester.binding.platformDispatcher.platformBrightnessTestValue =
            brightness;
        addTearDown(
          tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
        );
        await preview(tester, _Recorder(), liveFeedback: false);
        void verifyBars(SystemUiOverlayStyle expected) {
          final view = tester.binding.renderViews.single;
          final size = tester.view.physicalSize;
          final layer = view.debugLayer!;
          expect(
            layer
                .find<SystemUiOverlayStyle>(Offset(size.width / 2, 1))
                ?.statusBarIconBrightness,
            expected.statusBarIconBrightness,
          );
          expect(
            layer
                .find<SystemUiOverlayStyle>(
                  Offset(size.width / 2, size.height - 1),
                )
                ?.systemNavigationBarIconBrightness,
            expected.systemNavigationBarIconBrightness,
          );
        }

        verifyBars(darkSystemBars);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Open preview'), findsOneWidget);
        verifyBars(lightSystemBars);
        await tester.tap(find.text('Open preview'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
        await tester.tap(find.byKey(const Key('ready_rehearsal')));
        await tester.pump();
        expect(find.byKey(const Key('readiness_countdown')), findsOneWidget);
        verifyBars(darkSystemBars);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('rehearsal_timer')), findsOneWidget);
        verifyBars(darkSystemBars);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets(
    'end confirmation keeps time and recording active; cancel resumes same session',
    (tester) async {
      final recorder = _Recorder();
      await preview(tester, recorder, liveFeedback: false);
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('00:56'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('end_session')));
      await tester.tap(find.byKey(const Key('end_session')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(recorder.pauses, 0);
      expect(recorder.stops, 0);
      await tester.tap(find.text('Continue Rehearsal'));
      await tester.pumpAndSettle();
      expect(find.text('00:50'), findsOneWidget);
      expect(recorder.starts, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('confirmed end stops recording once after delayed dialog', (
    tester,
  ) async {
    final recorder = _Recorder();
    final state = await preview(tester, recorder, liveFeedback: false);
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.ensureVisible(find.byKey(const Key('end_session')));
    await tester.tap(find.byKey(const Key('end_session')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(const Key('confirm_end_session')));
    await tester.pump();
    await tester.pump();
    expect(recorder.stops, 1);
    expect(state.currentReport?.duration.inSeconds, 10);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'muting during rehearsal marks the final speech capture incomplete',
    (tester) async {
      final recorder = _Recorder();
      final state = await preview(tester, recorder, liveFeedback: false);
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('toggle_microphone')));
      await tester.tap(find.byKey(const Key('toggle_microphone')));
      await tester.pumpAndSettle();
      expect(find.text('Mute microphone?'), findsOneWidget);
      expect(recorder.pauses, 0);
      await tester.tap(find.text('Keep recording'));
      await tester.pumpAndSettle();
      expect(recorder.pauses, 0);
      expect(
        find.byKey(const Key('recording_incomplete_status')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('toggle_microphone')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_mute')));
      await tester.pumpAndSettle();
      expect(recorder.pauses, 1);
      await tester.tap(find.byKey(const Key('toggle_microphone')));
      await tester.pump();
      expect(recorder.resumes, 1);
      expect(
        find.byKey(const Key('recording_incomplete_status')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Restart for a complete recording'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('end_session')));
      await tester.tap(find.byKey(const Key('end_session')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_end_session')));
      await tester.pump();
      await tester.pump();
      expect(state.currentReport?.speechAudioIncomplete, isTrue);
      expect(state.currentReport?.provisionalOverallScore, isNull);
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(find.text('Performance Report'), findsOneWidget);
      expect(
        find.byKey(const Key('report_transcription_error')),
        findsOneWidget,
      );
      expect(
        find.textContaining('No rehearsal audio was recorded.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('before starting a new rehearsal'),
        findsOneWidget,
      );
      expect(find.textContaining('Retry audio'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('backgrounding active rehearsal marks speech capture uncertain', (
    tester,
  ) async {
    final recorder = _Recorder();
    final state = await preview(tester, recorder, liveFeedback: false);
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    final notice = find.semantics.byLabel(
      RegExp('Recording Incomplete.*Restart'),
    );
    expect(notice, findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(notice, findsOneWidget);
    expect(
      find.byKey(const Key('recording_incomplete_status')),
      findsOneWidget,
    );
    expect(
      tester
          .getSemantics(
            find.bySemanticsLabel(RegExp('Recording Incomplete.*Restart')),
          )
          .getSemanticsData()
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    await tester.ensureVisible(find.byKey(const Key('end_session')));
    await tester.tap(find.byKey(const Key('end_session')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_end_session')));
    await tester.pump();
    await tester.pump();
    expect(state.currentReport?.speechAudioIncomplete, isTrue);
    expect(state.currentReport?.provisionalOverallScore, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  for (final level in AmbientNoiseLevel.values) {
    testWidgets('${level.name} noise status and start behavior', (
      tester,
    ) async {
      final noise = _Noise(AmbientNoiseResult(level: level, rms: 0.02));
      final recorder = _Recorder();
      await preview(tester, recorder, noise: noise, liveFeedback: false);
      expect(noise.checks, 1);
      final label = switch (level) {
        AmbientNoiseLevel.quiet => 'Quiet',
        AmbientNoiseLevel.moderate => 'Moderate',
        AmbientNoiseLevel.noisy => 'Noisy',
      };
      expect(find.text('Ambient noise: $label'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pumpAndSettle();
      expect(noise.stopped, isTrue);
      expect(recorder.starts, 0);
      if (level == AmbientNoiseLevel.noisy) {
        expect(find.text('Noisy environment'), findsOneWidget);
        expect(find.byKey(const Key('readiness_countdown')), findsNothing);
        await tester.tap(find.text('Go back'));
        await tester.pumpAndSettle();
        expect(noise.checks, 2);
        await tester.tap(find.byKey(const Key('ready_rehearsal')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('continue_noisy_rehearsal')));
        await tester.pump();
      }
      expect(find.byKey(const Key('readiness_countdown')), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('01:00'), findsOneWidget);
      expect(noise.checks, level == AmbientNoiseLevel.noisy ? 2 : 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(noise.disposed, isTrue);
    });
  }

  testWidgets('Denied microphone permission shows Unavailable safely', (
    tester,
  ) async {
    await preview(tester, _Recorder(), liveFeedback: false);
    expect(find.text('Ambient noise: Unavailable'), findsOneWidget);
    expect(
      find.textContaining('Camera not detected or unavailable'),
      findsOneWidget,
    );
    expect(find.textContaining('Microphone permission needed'), findsOneWidget);
    expect(find.byKey(const Key('ambient_noise_retry')), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Ambient noise: Unavailable'), findsOneWidget);
    expect(microphoneRequests, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('Backgrounding stops sampling without starting rehearsal', (
    tester,
  ) async {
    final noise = _Noise(const AmbientNoiseResult.unavailable('Unused'))
      ..pending = Completer<AmbientNoiseResult>();
    final recorder = _Recorder();
    await preview(tester, recorder, noise: noise);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(noise.stopped, isTrue);
    expect(recorder.starts, 0);
    expect(find.byKey(const Key('rehearsal_timer')), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(noise.checks, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'Noise changes automatically and stops refreshing for rehearsal',
    (tester) async {
      final noise = _Noise(
        const AmbientNoiseResult(level: AmbientNoiseLevel.quiet, rms: 0),
      );
      final recorder = _Recorder();
      await preview(tester, recorder, noise: noise);
      expect(find.text('Ambient noise: Quiet'), findsOneWidget);
      expect(find.byKey(const Key('ambient_noise_retry')), findsNothing);
      for (final level in [
        AmbientNoiseLevel.moderate,
        AmbientNoiseLevel.noisy,
        AmbientNoiseLevel.quiet,
      ]) {
        noise.result = AmbientNoiseResult(level: level, rms: 0.02);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        final label = level.name[0].toUpperCase() + level.name.substring(1);
        expect(find.text('Ambient noise: $label'), findsOneWidget);
        expect(recorder.starts, 0);
        expect(find.byKey(const Key('rehearsal_timer')), findsNothing);
      }
      final checks = noise.checks;
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      expect(noise.checks, checks);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'Interrupted refresh retains Noisy warning and resumes after Go back',
    (tester) async {
      final noise = _Noise(
        const AmbientNoiseResult(level: AmbientNoiseLevel.noisy, rms: 0.1),
      );
      await preview(tester, _Recorder(), noise: noise);
      noise.pending = Completer<AmbientNoiseResult>();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Ambient noise: Noisy'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pumpAndSettle();
      expect(find.text('Noisy environment'), findsOneWidget);
      final checks = noise.checks;
      noise.pending = null;
      noise.result = const AmbientNoiseResult(
        level: AmbientNoiseLevel.quiet,
        rms: 0,
      );
      await tester.tap(find.text('Go back'));
      await tester.pumpAndSettle();
      expect(find.text('Ambient noise: Quiet'), findsOneWidget);
      expect(noise.checks, checks + 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('Unavailable noise input never blocks rehearsal', (tester) async {
    final noise = _Noise(
      const AmbientNoiseResult.unavailable('Microphone unavailable'),
    );
    await preview(tester, _Recorder(), noise: noise);
    expect(find.text('Ambient noise: Unavailable'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    expect(find.byKey(const Key('readiness_countdown')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'Unavailable input recovers automatically without a retry button',
    (tester) async {
      final noise = _Noise(const AmbientNoiseResult.unavailable('Input busy'));
      await preview(tester, _Recorder(), noise: noise);
      expect(find.text('Ambient noise: Unavailable'), findsOneWidget);
      noise.result = const AmbientNoiseResult(
        level: AmbientNoiseLevel.quiet,
        rms: 0,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Ambient noise: Quiet'), findsOneWidget);
      expect(noise.checks, 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('Cancelling countdown resumes automatic checks', (tester) async {
    final noise = _Noise(
      const AmbientNoiseResult(level: AmbientNoiseLevel.quiet, rms: 0),
    );
    await preview(tester, _Recorder(), noise: noise);
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(noise.checks, 1);
    noise.result = const AmbientNoiseResult(
      level: AmbientNoiseLevel.moderate,
      rms: 0.02,
    );
    await tester.tap(find.byKey(const Key('cancel_countdown')));
    await tester.pumpAndSettle();
    expect(noise.checks, 2);
    expect(find.text('Ambient noise: Moderate'), findsOneWidget);
    expect(find.byKey(const Key('rehearsal_timer')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'Ready waits for noise shutdown before countdown, no time is counted',
    (tester) async {
      final noise = _Noise(const AmbientNoiseResult.unavailable('Unused'))
        ..pending = Completer<AmbientNoiseResult>()
        ..stopGate = Completer<void>();
      final recorder = _Recorder();
      await preview(tester, recorder, noise: noise);
      expect(find.text('Ambient noise: Checking...'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const Key('readiness_countdown')), findsNothing);
      expect(find.byKey(const Key('rehearsal_timer')), findsNothing);
      expect(recorder.starts, 0);
      noise.stopGate!.complete();
      await tester.pump();
      expect(find.byKey(const Key('readiness_countdown')), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('01:00'), findsOneWidget);
      expect(noise.checks, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('Back during ambient sampling disposes mic and saves nothing', (
    tester,
  ) async {
    final noise = _Noise(const AmbientNoiseResult.unavailable('Unused'))
      ..pending = Completer<AmbientNoiseResult>();
    final recorder = _Recorder();
    final state = await preview(tester, recorder, noise: noise);
    final count = state.sessions.length;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(noise.disposed, isTrue);
    expect(noise.stopped, isTrue);
    expect(recorder.starts, 0);
    expect(state.sessions.length, count);
    expect(state.currentReport, isNull);
  });

  testWidgets(
    'Microphone does not start until all three countdown seconds pass',
    (tester) async {
      final recorder = _Recorder();
      final screenAwake = _ScreenAwake();
      await preview(tester, recorder, screenAwake: screenAwake);
      await tester.pump(const Duration(minutes: 2));
      expect(recorder.starts, 0);
      expect(screenAwake.enableCalls, 0);
      expect(find.text('REC'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        expect(recorder.starts, 0);
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump(const Duration(milliseconds: 999));
      expect(recorder.starts, 0);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(recorder.starts, 1);
      expect(find.text('01:00'), findsOneWidget);
      expect(screenAwake.enableCalls, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(recorder.disposed, isTrue);
      expect(screenAwake.disableCalls, 1);
    },
  );

  // A configured fake recorder is essential: the original bug fired only
  // while _recording was true, regardless of whether input audio was silent.
  testWidgets(
    'Silent recording never emits automatic filler alerts or counts',
    (tester) async {
      final recorder = _Recorder();
      await preview(tester, recorder, liveFeedback: false);
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(recorder.starts, 1);
      expect(recorder.hasStarted, isTrue);
      final fillerCard = find.byKey(const Key('filler_metric'));
      for (var second = 1; second <= 35; second++) {
        await tester.pump(const Duration(seconds: 1));
        expect(find.textContaining('Filler word detected'), findsNothing);
        expect(
          find.descendant(of: fillerCard, matching: find.text('After session')),
          findsOneWidget,
        );
      }
      expect(find.text('No fillers detected'), findsNothing);
      expect(find.byKey(const Key('test_camera_alert')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('camera_attention_metric')),
          matching: find.text('Unavailable'),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('Manual simulation controls are absent from student rehearsal', (
    tester,
  ) async {
    await preview(tester, _Recorder());
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.byKey(const Key('prototype_alert_controls')), findsNothing);
    expect(find.byKey(const Key('test_filler_alert')), findsNothing);
    expect(find.byKey(const Key('test_fast_speech_alert')), findsNothing);
    expect(find.text('Test live alerts'), findsNothing);
    expect(find.text('82%'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('camera_attention_metric')),
        matching: find.text('Unavailable'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  Future<void> startRehearsal(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    expect(find.byKey(const Key('readiness_countdown')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('countdown confines focus and Cancel restores the ready button', (
    tester,
  ) async {
    final recorder = _Recorder();
    await preview(tester, recorder);
    final ready = find.byKey(const Key('ready_rehearsal'));
    await tester.ensureVisible(ready);
    await tester.tap(ready);
    await tester.pump();
    await tester.pump();
    final cancel = find.byKey(const Key('cancel_countdown'));
    expect(cancel.hitTestable(), findsOneWidget);
    expect(
      tester.widget<TextButton>(cancel).focusNode!.hasPrimaryFocus,
      isTrue,
    );
    expect(find.semantics.byLabel('Back to device check'), findsNothing);
    expect(
      find.byKey(const Key('leave_readiness')).hitTestable(),
      findsNothing,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      tester.widget<TextButton>(cancel).focusNode!.hasPrimaryFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(cancel, findsNothing);
    expect(
      tester.widget<FilledButton>(ready).focusNode!.hasPrimaryFocus,
      isTrue,
    );
    expect(recorder.starts, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'processing isolates controls and exposes a live status until navigation',
    (tester) async {
      final recorder = _Recorder()..stopGate = Completer<void>();
      final state = await preview(tester, recorder, liveFeedback: false);
      await startRehearsal(tester);
      await tester.tap(find.byKey(const Key('end_session')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_end_session')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.byKey(const Key('transcribing_rehearsal')), findsOneWidget);
      expect(
        tester
            .getSemantics(find.text('Transcribing rehearsal...'))
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(find.semantics.byLabel('Restart'), findsNothing);
      expect(find.semantics.byLabel('End Session'), findsNothing);
      expect(
        find.byKey(const Key('toggle_camera')).hitTestable(),
        findsNothing,
      );
      expect(find.byKey(const Key('end_session')).hitTestable(), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byKey(const Key('confirm_restart_session')), findsNothing);
      expect(recorder.stops, 1);
      recorder.stopGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(state.currentReport, isNotNull);
      // Only flush frames: no clock advancement for a second analysis screen.
      expect(find.byType(ReportScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.byKey(const Key('transcribing_rehearsal')), findsNothing);
      expect(find.byType(RehearsalScreen, skipOffstage: false), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(ReportScreen, skipOffstage: false), findsOneWidget);
      expect(recorder.stops, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  for (final size in [const Size(320, 568), const Size(568, 320)]) {
    for (final coaching in [false, true]) {
      testWidgets(
        'live accessibility $size with 2x text, interruption and coaching $coaching',
        (tester) async {
          final recorder = _Recorder();
          await preview(
            tester,
            recorder,
            liveFeedback: coaching,
            size: size,
            textScale: 2,
            insets: size.width > size.height
                ? const EdgeInsets.fromLTRB(24, 0, 12, 16)
                : const EdgeInsets.fromLTRB(0, 24, 0, 16),
          );
          await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
          await tester.tap(find.byKey(const Key('ready_rehearsal')));
          await tester.pump();
          await tester.pump();
          expect(
            find.byKey(const Key('cancel_countdown')).hitTestable(),
            findsOneWidget,
          );
          await tester.pump(const Duration(seconds: 3));
          await tester.pump();
          await tester.pump();
          final mic = find.byKey(const Key('toggle_microphone'));
          expect(mic.hitTestable(), findsOneWidget);
          expect(
            find.bySemanticsLabel(RegExp('Recording Incomplete')),
            findsNothing,
          );
          await tester.tap(mic);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('confirm_mute')));
          await tester.pumpAndSettle();
          final status = find.bySemanticsLabel(
            RegExp('Recording Incomplete.*Restart'),
          );
          expect(status, findsOneWidget);
          final node = tester.getSemantics(status);
          expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
          final bounds = tester.getRect(
            find.byKey(const Key('recording_incomplete_status')),
          );
          expect(bounds.top, greaterThan(0));
          expect(bounds.bottom, lessThan(tester.getTopLeft(mic).dy));
          expect(
            bounds.bottom,
            lessThan(
              tester.getTopLeft(find.byKey(const Key('end_session'))).dy,
            ),
          );
          // Exercise the screen's existing listenables, not the camera or detectors.
          final feedback = tester.widget<LiveFeedbackOverlay>(
            find.byType(LiveFeedbackOverlay),
          );
          final face = feedback.faceWarning as ValueNotifier<bool>;
          final posture =
              feedback.postureWarning as ValueNotifier<PostureWarningType?>;
          final framing =
              feedback.framingWarning as ValueNotifier<CameraFramingState?>;
          for (final value in [true, false, true]) {
            face.value = value;
            posture.value = PostureWarningType.adjustPosture;
            framing.value = CameraFramingState.tooClose;
            await tester.pump(const Duration(seconds: 1));
            expect(tester.getSemantics(status).id, node.id);
            expect(status, findsOneWidget);
          }
          expect(
            find.semantics.byLabel(RegExp('Please face the camera')),
            coaching ? findsOneWidget : findsNothing,
          );
          expect(
            find.semantics.byLabel(RegExp('Adjust your posture')),
            coaching ? findsOneWidget : findsNothing,
          );
          for (final key in [
            'toggle_microphone',
            'toggle_camera',
            'restart_session',
            'end_session',
          ]) {
            expect(find.byKey(Key(key)).hitTestable(), findsOneWidget);
          }
          await tester.tap(mic);
          await tester.pumpAndSettle();
          expect(tester.getSemantics(status).id, node.id);
          await tester.tap(find.byKey(const Key('end_session')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('confirm_end_session')).hitTestable(),
            findsOneWidget,
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('restart_session')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('confirm_restart_session')));
          await tester.pumpAndSettle();
          expect(status, findsNothing);
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
        },
      );
    }
  }

  testWidgets('time limit closes an unanswered mute prompt without muting', (
    tester,
  ) async {
    final recorder = _Recorder();
    final state = await preview(tester, recorder, liveFeedback: false);
    await startRehearsal(tester);
    await tester.tap(find.byKey(const Key('toggle_microphone')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm_mute')), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm_mute')), findsNothing);
    expect(recorder.pauses, 0);
    expect(recorder.stops, 1);
    expect(state.currentReport?.speechAudioIncomplete, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test(
    'transcription guidance preserves the cause without offering audio retry',
    () {
      for (final (type, hint) in [
        (TranscriptionFailureType.noInternet, 'internet'),
        (TranscriptionFailureType.emptyTranscript, 'microphone'),
        (TranscriptionFailureType.missingApiKey, 'teacher'),
        (TranscriptionFailureType.missingAudio, 'microphone'),
        (TranscriptionFailureType.timeout, 'connection'),
        (TranscriptionFailureType.apiFailure, 'service'),
        (TranscriptionFailureType.invalidResponse, 'service'),
      ]) {
        final message = transcriptionRecoveryMessage(
          TranscriptionException(type, 'Specific cause: ${type.name}.'),
        );
        expect(message, startsWith('Specific cause: ${type.name}.'));
        expect(message.toLowerCase(), contains(hint));
        expect(message, contains('new rehearsal'));
        expect(message.toLowerCase(), isNot(contains('retry audio')));
      }
    },
  );

  test('upload size failures recommend a shorter new attempt, not waiting', () {
    final message = transcriptionRecoveryMessage(
      const TranscriptionException(
        TranscriptionFailureType.apiFailure,
        'The rehearsal audio exceeds the app upload limit.',
      ),
    );
    expect(message, contains('upload limit'));
    expect(message, contains('shorter target duration'));
  });

  testWidgets(
    'restarting after a confirmed mute clears the incomplete status',
    (tester) async {
      final recorder = _Recorder();
      await preview(tester, recorder, liveFeedback: false);
      await startRehearsal(tester);
      await tester.tap(find.byKey(const Key('toggle_microphone')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_mute')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('recording_incomplete_status')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('restart_session')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_restart_session')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 30 && recorder.starts < 2; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(recorder.starts, 2);
      expect(
        find.byKey(const Key('recording_incomplete_status')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  for (final error in [
    const AudioRecordingException('Microphone permission is required'),
    StateError('Recorder unavailable'),
  ]) {
    testWidgets('recording error $error is visible with Live Feedback OFF', (
      tester,
    ) async {
      final recorder = _Recorder()..startError = error;
      await preview(
        tester,
        recorder,
        liveFeedback: false,
        liveWhisper: _LiveWhisper(() async => 'Unused'),
      );
      await startRehearsal(tester);
      final notice = find.byKey(const Key('system_rehearsal_alert'));
      expect(notice, findsOneWidget);
      expect(
        find.descendant(
          of: notice,
          matching: find.text(
            error is AudioRecordingException
                ? error.message
                : 'SpeakSync could not start microphone recording.',
          ),
        ),
        findsOneWidget,
      );
      expect(recorder.liveChunksRequested, isFalse);
      expect(find.byKey(const Key('rehearsal_timer')), findsNothing);
      expect(find.byKey(const Key('rehearsal_readiness')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2500));
      expect(notice, findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  testWidgets('camera permission warning survives Live Feedback OFF', (
    tester,
  ) async {
    await preview(
      tester,
      _Recorder(),
      liveFeedback: false,
      liveWhisper: _LiveWhisper(() async => 'Unused'),
    );
    await startRehearsal(tester);
    await tester.ensureVisible(find.byKey(const Key('toggle_camera')));
    await tester.tap(find.byKey(const Key('toggle_camera')));
    await tester.pump();
    expect(find.text('Camera is not ready yet.'), findsOneWidget);
    expect(find.byKey(const Key('system_rehearsal_alert')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('30-second reminder survives Live Feedback OFF', (tester) async {
    await preview(
      tester,
      _Recorder(),
      liveFeedback: false,
      liveWhisper: _LiveWhisper(() async => 'Unused'),
    );
    await startRehearsal(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(find.textContaining('30 seconds remaining'), findsOneWidget);
    expect(find.byKey(const Key('temporary_rehearsal_alert')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('filler alert cannot overwrite a timed operational reminder', (
    tester,
  ) async {
    final recorder = _Recorder();
    await preview(
      tester,
      recorder,
      liveWhisper: _LiveWhisper(() async => 'Good morning, kuan, everyone.'),
      inMemoryLiveFeedback: true,
    );
    await startRehearsal(tester);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 1));
    recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('30 seconds remaining'), findsOneWidget);
    expect(find.text('Filler detected: kuan'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.textContaining('30 seconds remaining'), findsNothing);
    expect(find.text('Filler detected: kuan'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Filler detected: kuan'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'empty chunks and failures cannot leave live pace indefinitely stale',
    (tester) async {
      final recorder = _Recorder();
      var result = 'Good morning, kuan, everyone.';
      var fail = false;
      await preview(
        tester,
        recorder,
        liveWhisper: _LiveWhisper(() async {
          if (fail) throw StateError('Network unavailable');
          return result;
        }),
        inMemoryLiveFeedback: true,
      );
      await startRehearsal(tester);
      recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
      await tester.pump();
      expect(find.text('Pace: Slow'), findsOneWidget);
      result = '';
      await tester.pump(const Duration(seconds: 10));
      recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
      await tester.pump();
      expect(find.text('Pace: Slow'), findsOneWidget);
      fail = true;
      await tester.pump(const Duration(seconds: 10));
      recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
      await tester.pump();
      expect(find.text('Pace: Slow'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('Pace: Slow'), findsNothing);
      expect(find.text('Listening...'), findsOneWidget);
      expect(find.byKey(const Key('rehearsal_timer')), findsOneWidget);
      fail = false;
      result = 'Good morning, kuan, everyone.';
      recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
      await tester.pump();
      // Allow the async test transcriber to deliver its recovery result.
      await tester.pump();
      expect(find.text('Pace: Slow'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'muting microphone clears outdated pace and filler alerts immediately',
    (tester) async {
      final recorder = _Recorder();
      await preview(
        tester,
        recorder,
        liveWhisper: _LiveWhisper(() async => 'Good morning, kuan, everyone.'),
        inMemoryLiveFeedback: true,
      );
      await startRehearsal(tester);
      recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
      await tester.pump();
      expect(find.text('Pace: Slow'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('toggle_microphone')));
      await tester.tap(find.byKey(const Key('toggle_microphone')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_mute')));
      await tester.pumpAndSettle();
      expect(recorder.pauses, 1);
      expect(find.text('Pace: Slow'), findsNothing);
      expect(find.text('Filler detected: kuan'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('live_pace_metric')),
          matching: find.text('Mic off'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('toggle_microphone')));
      await tester.pump();
      expect(recorder.resumes, 1);
      expect(find.text('Pace: Slow'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  // Run with --dart-define=GROQ_API_KEY=readiness-test-placeholder.
  // The injected recorder and in-memory processor prevent hardware or network access.
  testWidgets('one partial Whisper result updates filler alert and live pace', (
    tester,
  ) async {
    final recorder = _Recorder();
    final whisper = _LiveWhisper(() async => 'Good morning, kuan, everyone.');
    await preview(
      tester,
      recorder,
      liveWhisper: whisper,
      inMemoryLiveFeedback: true,
    );
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump();
    expect(recorder.liveChunksRequested, isTrue);
    expect(find.byKey(const Key('rehearsal_timer')), findsOneWidget);
    expect(recorder.liveAudio.hasListener, isTrue);
    recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
    await tester.pump();
    expect(whisper.requests, 1);
    expect(find.text('Filler detected: kuan'), findsOneWidget);
    final frame = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label ==
              'Live rehearsal camera. Keep your face and waist visible.',
    );
    expect(
      find.descendant(
        of: frame,
        matching: find.byKey(const Key('temporary_rehearsal_alert')),
      ),
      findsOneWidget,
    );
    final previewRect = tester.getRect(frame);
    final alertRect = tester.getRect(
      find.byKey(const Key('temporary_rehearsal_alert')),
    );
    expect(previewRect.contains(alertRect.topLeft), isTrue);
    expect(previewRect.contains(alertRect.bottomRight), isTrue);
    expect(find.text('Pace: Slow'), findsOneWidget);
    expect(find.text('24 WPM recent average'), findsOneWidget);
    expect(find.text('After session'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.text('Filler detected: kuan'), findsNothing);
    expect(find.byKey(const Key('rehearsal_timer')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('failed live Whisper request leaves rehearsal timer running', (
    tester,
  ) async {
    final recorder = _Recorder();
    final whisper = _LiveWhisper(
      () async => throw const TranscriptionException(
        TranscriptionFailureType.apiFailure,
        'Rate limit',
      ),
    );
    await preview(
      tester,
      recorder,
      liveWhisper: whisper,
      inMemoryLiveFeedback: true,
    );
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('rehearsal_timer')), findsOneWidget);
    recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(whisper.requests, 1);
    expect(find.text('Filler detected: kuan'), findsNothing);
    expect(find.text('Listening...'), findsOneWidget);
    expect(find.text('00:56'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('live pace reuses chunks when filler monitoring is off', (
    tester,
  ) async {
    final recorder = _Recorder();
    final whisper = _LiveWhisper(() async => List.filled(25, 'word').join(' '));
    await preview(
      tester,
      recorder,
      monitorFillers: false,
      liveWhisper: whisper,
      inMemoryLiveFeedback: true,
    );
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(recorder.liveChunksRequested, isTrue);
    recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
    await tester.pump();
    expect(whisper.requests, 1);
    expect(find.text('Pace: Target'), findsOneWidget);
    expect(find.text('150 WPM recent average'), findsOneWidget);
    expect(find.textContaining('Filler detected:'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('live feedback disabled never requests live chunks', (
    tester,
  ) async {
    final recorder = _Recorder();
    final whisper = _LiveWhisper(() async => 'Kuan');
    await preview(tester, recorder, liveFeedback: false, liveWhisper: whisper);
    await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
    await tester.tap(find.byKey(const Key('ready_rehearsal')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(recorder.liveChunksRequested, isFalse);
    recorder.liveAudio.add(Uint8List.fromList([1, 0, 2, 0]));
    await tester.pump(const Duration(seconds: 2));
    expect(whisper.requests, 0);
    expect(find.text('After session'), findsNWidgets(2));
    expect(find.text('Listening...'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'Back during microphone startup discards audio and saves nothing',
    (tester) async {
      final recorder = _Recorder()..startGate = Completer<void>();
      final state = await preview(tester, recorder);
      final savedCount = state.sessions.length;
      await tester.ensureVisible(find.byKey(const Key('ready_rehearsal')));
      await tester.tap(find.byKey(const Key('ready_rehearsal')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(recorder.starts, 1);
      expect(find.byKey(const Key('rehearsal_timer')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      recorder.startGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(recorder.cancellations, 1);
      expect(recorder.disposed, isTrue);
      expect(state.currentReport, isNull);
      expect(state.sessions.length, savedCount);
      expect(find.text('Open preview'), findsOneWidget);
    },
  );
}
