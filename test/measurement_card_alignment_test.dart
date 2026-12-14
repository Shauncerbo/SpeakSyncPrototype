import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/services/filler_analysis.dart';
import 'package:speaksync_prototype/services/speaking_pace.dart';
import 'package:speaksync_prototype/widgets/filler_frequency_card.dart';
import 'package:speaksync_prototype/widgets/speaking_pace_card.dart';

void main() {
  for (final width in [320.0, 600.0]) {
    testWidgets('measurement values align right at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final duration = const Duration(minutes: 1);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SpeakingPaceCard(
                  pace: SpeakingPace.fromTranscript('hello world', duration),
                ),
                FillerFrequencyCard(
                  analysis: FillerAnalysis.fromTranscript('um hello', duration),
                ),
              ],
            ),
          ),
        ),
      );

      for (final entry in [
        (find.byType(SpeakingPaceCard), '2.0', 'WPM'),
        (find.byType(FillerFrequencyCard), '1.00', 'fillers/min'),
      ]) {
        final card = tester.getRect(
          find.descendant(of: entry.$1, matching: find.byType(Card)),
        );
        final value = tester.getRect(
          find.descendant(of: entry.$1, matching: find.text(entry.$2)),
        );
        final unit = tester.getRect(
          find.descendant(of: entry.$1, matching: find.text(entry.$3)),
        );
        expect(value.right, closeTo(unit.right, 0.01));
        // Card's default outer margin is 4 and its content padding is 15.
        expect(value.right, closeTo(card.right - 19, 0.01));
        expect((value.top + unit.bottom) / 2, closeTo(card.center.dy, 0.01));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
