import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/widgets/common_widgets.dart';
import 'package:speaksync_prototype/widgets/brand_waves.dart';

double contrast(Color first, Color second) {
  final a = first.computeLuminance() + .05;
  final b = second.computeLuminance() + .05;
  return a > b ? a / b : b / a;
}

void main() {
  test('brand text, focus boundaries and dark controls have contrast', () {
    for (final background in [surface, pageBackground]) {
      for (final text in [navy, primaryBlue, accentTeal, mutedText]) {
        expect(
          contrast(text, background),
          greaterThanOrEqualTo(4.5),
          reason: '$text on $background',
        );
      }
      expect(contrast(slate, background), greaterThanOrEqualTo(3));
      expect(contrast(brandTeal, background), greaterThanOrEqualTo(3));
    }
    for (final background in [navy, splashDepth]) {
      for (final foreground in [surface, brightTeal, onNavySecondary]) {
        expect(contrast(foreground, background), greaterThanOrEqualTo(4.5));
      }
    }
    expect(contrast(primaryBlue, surface), greaterThanOrEqualTo(4.5));
    expect(buildAppTheme().brightness, Brightness.light);
    expect(buildAppTheme().textTheme.bodyMedium!.fontFamily, 'Roboto');
  });

  testWidgets(
    'only the approved logo and its transparent symbol are runtime branding images',
    (tester) async {
      await tester.runAsync(() async {
        final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
        final assets = manifest.listAssets().where(
          (s) => s.startsWith('assets/branding/'),
        );
        expect(
          assets,
          unorderedEquals([
            'assets/branding/speaksync_logo.png',
            'assets/branding/speaksync_symbol.png',
          ]),
        );
        for (final path in assets) {
          final data = await rootBundle.load(path);
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
          final bitmap = (await codec.getNextFrame()).image;
          final pixels = (await bitmap.toByteData())!;
          expect(pixels.getUint8(3), 0);
          if (path.endsWith('_symbol.png')) {
            // The region inside the bubble between the bars must show the navy surface.
            expect(
              pixels.getUint8(
                4 *
                        ((bitmap.height ~/ 2) * bitmap.width +
                            (bitmap.width * .26).round()) +
                    3,
              ),
              0,
            );
            expect(bitmap.width / bitmap.height, closeTo(1.13, .01));
          } else {
            expect(bitmap.width, 1254);
            expect(bitmap.height, 1254);
          }
          bitmap.dispose();
          codec.dispose();
        }
      });
    },
  );

  test(
    'launcher masks keep the adaptive mark inside the central safe area',
    () async {
      const res = 'android/app/src/main/res';
      for (final item in {
        'mdpi': 48,
        'hdpi': 72,
        'xhdpi': 96,
        'xxhdpi': 144,
        'xxxhdpi': 192,
      }.entries) {
        for (final adaptive in [true, false]) {
          final name = adaptive ? 'ic_launcher_foreground' : 'ic_launcher';
          final bytes = await File(
            '$res/mipmap-${item.key}/$name.png',
          ).readAsBytes();
          final codec = await ui.instantiateImageCodec(bytes);
          final bitmap = (await codec.getNextFrame()).image;
          final side = adaptive ? item.value * 108 ~/ 48 : item.value;
          expect(bitmap.width, side);
          expect(bitmap.height, side);
          final data = (await bitmap.toByteData())!;
          var ink = 0;
          for (var y = 0; y < side; y++) {
            for (var x = 0; x < side; x++) {
              if (data.getUint8(4 * (y * side + x) + 3) < 48) continue;
              ink++;
              if (adaptive) {
                final dx = (x + .5) / side - .5;
                final dy = (y + .5) / side - .5;
                if (dx * dx + dy * dy > (33 / 108) * (33 / 108)) {
                  fail('Outside safe circle: $name ${item.key} ($x,$y)');
                }
              }
            }
          }
          expect(ink, greaterThan(side * side * (adaptive ? .04 : .65)));
          codec.dispose();
          bitmap.dispose();
        }
      }
    },
  );

  testWidgets(
    'scaled app headers retain one logo label and responsive footer',
    (tester) async {
      for (final size in [
        const Size(320, 568),
        const Size(568, 320),
        const Size(800, 1280),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(2),
              ),
              child: const Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 96,
                      child: BrandWaves(),
                    ),
                    SafeArea(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: SpeakSyncLogo(size: 40),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(find.bySemanticsLabel('SpeakSync logo'), findsOneWidget);
        expect(tester.getSize(find.byType(BrandWaves)).width, size.width);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
