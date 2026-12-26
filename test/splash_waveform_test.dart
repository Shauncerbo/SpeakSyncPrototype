import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/widgets/splash_waveform_logo.dart';

const _asset = 'assets/branding/speaksync_symbol.png';
const _mark = Key('test_mark');

Widget _host({bool reduced = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduced),
  child: const Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: SplashWaveformLogo(key: _mark, size: 684)),
  ),
);

Future<ByteData> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find
        .descendant(
          of: find.byKey(_mark),
          matching: find.byType(RepaintBoundary),
        )
        .first,
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    expect(image.width, 684);
    expect(image.height, 606);
    final pixels = await image.toByteData();
    image.dispose();
    return pixels;
  }))!;
}

void main() {
  testWidgets(
    '200 ms steps preserve the approved outline and six bar masks for two cycles',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(750, 740);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const SizedBox());
      final original = (await tester.runAsync(() async {
        final data = await rootBundle.load(_asset);
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        final bitmap = (await codec.getNextFrame()).image;
        final pixels = await bitmap.toByteData();
        bitmap.dispose();
        codec.dispose();
        await precacheImage(
          const ExactAssetImage(_asset),
          tester.element(find.byType(SizedBox).first),
        );
        return pixels;
      }))!;
      await tester.pumpWidget(_host());
      final mark = find.byKey(const Key('splash_waveform'));
      final painter = tester.widget<CustomPaint>(mark).painter!;
      const centers = [128, 208, 291, 378, 471, 554];
      void checkColors(ByteData data, int step) {
        for (final (index, x) in centers.indexed) {
          // rawRgba is premultiplied: antialiased or translucent source ink
          // scales all three channels by its original coverage.
          final i = 4 * (270 * 684 + x);
          final alpha = data.getUint8(i + 3);
          expect(alpha, greaterThan(230));
          final color = index == step ? [45, 212, 191] : [255, 255, 255];
          for (var c = 0; c < 3; c++) {
            expect(
              data.getUint8(i + c),
              closeTo(color[c] * alpha / 255, 1),
              reason: 'step $step, bar ${index + 1}, channel $c',
            );
          }
        }
      }

      final initial = await _pixels(tester);
      checkColors(initial, 0);
      for (var step = 1; step <= 12; step++) {
        await tester.pump(const Duration(milliseconds: 199));
        checkColors(await _pixels(tester), (step - 1) % 6);
        await tester.pump(const Duration(milliseconds: 1));
        final frame = await _pixels(tester);
        checkColors(frame, step % 6);
        expect(tester.widget<CustomPaint>(mark).painter, same(painter));
        if (step <= 6) {
          for (var y = 0; y < 606; y++) {
            for (var x = 0; x < 684; x++) {
              final offset = 4 * (684 * y + x);
              if ((frame.getUint8(offset + 3) - original.getUint8(offset + 3))
                      .abs() >
                  1) {
                fail('Changed source alpha at $x,$y, step $step');
              }
              if ((x < 92 || x >= 589 || y < 85 || y >= 439) &&
                  frame.getUint32(offset) != original.getUint32(offset)) {
                fail('Changed outline at $x,$y, step $step');
              }
            }
          }
        }
      }
      expect(find.bySemanticsLabel('Starting SpeakSync'), findsOneWidget);
      await tester.pumpWidget(_host(reduced: true));
      expect(mark, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      final staticLogo = await _pixels(tester);
      for (var i = 0; i < staticLogo.lengthInBytes; i += 4) {
        if (staticLogo.getUint32(i) != original.getUint32(i)) {
          fail('Reduced motion changed source pixel ${i ~/ 4}');
        }
      }
      await tester.pump(const Duration(milliseconds: 1250));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(_host());
      checkColors(await _pixels(tester), 0);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
