import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/app.dart';
import 'package:speaksync_prototype/models/practice_settings.dart';
import 'package:speaksync_prototype/screens/practice_flow.dart';
import 'package:speaksync_prototype/services/internet_connectivity_service.dart';
import 'package:speaksync_prototype/state/app_state.dart';

class _Online implements InternetConnectivity {
  _Online([this.probe]);
  final Future<bool> Function()? probe;
  @override
  Future<bool> check() async => probe == null ? true : await probe!();

  @override
  Stream<bool> get statusChanges => const Stream.empty();
}

void main() {
  Future<void> pumpCheck(
    WidgetTester tester, {
    required bool camera,
    required bool microphone,
    Future<bool> Function()? cameraProbe,
    Future<bool> Function()? microphoneProbe,
    Future<bool> Function()? networkProbe,
  }) async {
    final state = AppState()
      ..setCurrentSetup(
        const PracticeSettings(
          speechTitle: 'Device readiness',
          speechType: 'Impromptu',
          languageMode: 'Mixed Language',
          selectedDuration: '1 minute',
          monitorBodyLanguage: true,
          monitorCameraAttention: true,
          monitorFillers: true,
          monitorPace: true,
          enableLiveFeedback: true,
        ),
      );
    await tester.pumpWidget(
      AppStateScope(
        notifier: state,
        child: AppTimingScope(
          splashDuration: Duration.zero,
          internetConnectivity: _Online(networkProbe),
          enforceDeviceReadiness: true,
          child: MaterialApp(
            home: DeviceCheckScreen(
              cameraAvailabilityCheck: cameraProbe ?? () async => camera,
              microphoneAvailabilityCheck:
                  microphoneProbe ?? () async => microphone,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    if (cameraProbe == null) await tester.pumpAndSettle();
  }

  testWidgets('publishes each real result without advancing the clock', (
    tester,
  ) async {
    final camera = Completer<bool>();
    final microphone = Completer<bool>();
    final internet = Completer<bool>();
    final order = <String>[];
    await pumpCheck(
      tester,
      camera: true,
      microphone: true,
      cameraProbe: () {
        order.add('camera');
        return camera.future;
      },
      microphoneProbe: () {
        order.add('microphone');
        return microphone.future;
      },
      networkProbe: () {
        order.add('internet');
        return internet.future;
      },
    );
    expect(order, ['camera']);
    camera.complete(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('Ready'), findsOneWidget);
    expect(order, ['camera', 'microphone']);
    microphone.complete(false);
    await tester.pump();
    await tester.pump();
    expect(find.text('Microphone unavailable'), findsOneWidget);
    expect(order, ['camera', 'microphone', 'internet']);
    internet.complete(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('Available'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('start_rehearsal')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('unavailable camera and microphone block camera preview', (
    tester,
  ) async {
    await pumpCheck(tester, camera: false, microphone: false);

    expect(
      find.textContaining('Camera not detected or unavailable'),
      findsOneWidget,
    );
    expect(find.textContaining('Microphone unavailable'), findsWidgets);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('start_rehearsal')),
    );
    expect(button.onPressed, isNull);
    expect(find.byKey(const Key('open_device_permissions')), findsOneWidget);
  });

  testWidgets('usable camera and microphone allow camera preview', (
    tester,
  ) async {
    await pumpCheck(tester, camera: true, microphone: true);

    final button = tester.widget<FilledButton>(
      find.byKey(const Key('start_rehearsal')),
    );
    expect(button.onPressed, isNotNull);
  });
}
