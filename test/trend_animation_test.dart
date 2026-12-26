import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/services/home_performance_overview.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/services/topic_score_trends.dart';
import 'package:speaksync_prototype/widgets/combined_performance_trend.dart';
import 'package:speaksync_prototype/widgets/home_performance_overview_panel.dart';

import 'phase_4d2_ranking_test.dart' as ranking;

Future<void> _mount(
  WidgetTester tester, {
  required bool home,
  bool active = true,
  bool reduced = false,
  double latest = 95,
}) async {
  final records = [
    ranking.measured('first', 85, 1),
    ranking.measured('second', latest, 2),
  ];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: TickerMode(
              enabled: active,
              child: SingleChildScrollView(
                child: home
                    ? HomePerformanceOverviewPanel(
                        overview: HomePerformanceOverview.fromHistory(
                          records,
                          userId: 'uid-a',
                        ),
                        onViewProgress: () {},
                      )
                    : CombinedPerformanceTrend(
                        trends: TopicScoreTrends(
                          TopicAttemptTracking.groupSessions(
                            records,
                            userId: 'uid-a',
                          ).single,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

CustomPainter _painter(WidgetTester tester, Finder plot) =>
    tester.widget<CustomPaint>(plot).painter!;

// Record draw commands behind the reveal clip, including not-yet-visible points.
class _Frame {
  _Frame(WidgetTester tester, Finder plot) {
    final canvas = TestRecordingCanvas();
    _painter(tester, plot).paint(canvas, tester.getSize(plot));
    for (final call in canvas.invocations) {
      final args = call.invocation.positionalArguments;
      switch (call.invocation.memberName) {
        case #clipRect:
          clip = args.first as Rect;
        case #drawLine:
          final ink = args[2] as Paint;
          if (ink.strokeWidth >= 2) {
            segments.add((args[0] as Offset, args[1] as Offset));
            alpha.add(ink.color.a);
          }
          if (ink.strokeWidth > 1 && ink.strokeWidth < 2) {
            guides.add((args.first as Offset).dx);
          }
      }
    }
  }
  Rect? clip;
  final segments = <(Offset, Offset)>[];
  final alpha = <double>[];
  final guides = <double>[];
}

Future<void> _press(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pump();
}

void main() {
  for (final home in [true, false]) {
    final name = home ? 'Home' : 'Progress';
    final plot = find.byKey(Key(home ? 'home_trend_chart' : 'combined_plot'));
    Future<void> mount(
      WidgetTester tester, {
      bool active = true,
      bool reduced = false,
      double latest = 95,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(540, 1800);
      addTearDown(tester.view.reset);
      await _mount(
        tester,
        home: home,
        active: active,
        reduced: reduced,
        latest: latest,
      );
    }

    testWidgets(
      '$name reveals saved coordinates by clipping, then fades selection without replay',
      (tester) async {
        await mount(tester);
        final size = tester.getSize(plot);
        final firstPainter = _painter(tester, plot);
        await tester.pump(const Duration(milliseconds: 250));
        final middle = _Frame(tester, plot);
        expect(middle.clip!.left, 0);
        expect(middle.clip!.width, inExclusiveRange(0, size.width));
        expect(_painter(tester, plot), same(firstPainter));
        final pad = home ? 8.0 : 10.0;
        expect(
          middle.segments,
          contains((
            Offset(size.width * .25, pad + .15 * (size.height - 2 * pad)),
            Offset(size.width * .75, pad + .05 * (size.height - 2 * pad)),
          )),
        );
        await tester.pump(const Duration(milliseconds: 250));
        final end = _Frame(tester, plot);
        expect(end.clip, isNull);
        expect(end.segments, middle.segments);
        expect(end.guides, [size.width * .75]);

        await tester.tapAt(
          tester.getTopLeft(plot) + Offset(size.width * .25, 30),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        final focus = _Frame(tester, plot);
        expect(focus.clip, isNull);
        expect(focus.guides, [size.width * .25, size.width * .75]);
        expect(focus.segments, end.segments);
        await tester.pump(const Duration(milliseconds: 100));
        expect(_Frame(tester, plot).guides, [size.width * .25]);
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      '$name waits for tab activation and does not replay on return or equivalent rebuild',
      (tester) async {
        await mount(tester, active: false);
        await tester.pump(const Duration(seconds: 1));
        await _mount(tester, home: home);
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          _Frame(tester, plot).clip!.width,
          inExclusiveRange(0, tester.getSize(plot).width),
        );
        await _mount(tester, home: home, active: false);
        await _mount(tester, home: home);
        expect(_Frame(tester, plot).clip, isNull);
        final before = _painter(tester, plot);
        await _mount(tester, home: home);
        expect(_painter(tester, plot).shouldRepaint(before), isFalse);
        await _mount(tester, home: home, latest: 89);
        expect(_painter(tester, plot).shouldRepaint(before), isTrue);
        expect(_Frame(tester, plot).clip, isNull);
      },
    );

    testWidgets(
      '$name reduced motion skips reveal and settles selection immediately',
      (tester) async {
        await mount(tester, reduced: true);
        expect(_Frame(tester, plot).clip, isNull);
        await tester.tapAt(tester.getTopLeft(plot) + const Offset(10, 20));
        await tester.pump();
        expect(_Frame(tester, plot).guides, [tester.getSize(plot).width * .25]);
        if (!home) {
          await _press(tester, 'combined_only_pace');
          expect(_Frame(tester, plot).alpha, [1.0]);
          await _press(tester, 'combined_show_all');
          expect(_Frame(tester, plot).alpha, everyElement(1.0));
        }
        await tester.pumpAndSettle();
      },
    );

    testWidgets('$name disposes active reveal and highlight tickers', (
      tester,
    ) async {
      await mount(tester);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(tester.getTopLeft(plot) + const Offset(10, 20));
      await tester.pump();
      if (!home) await _press(tester, 'combined_toggle_pace');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.binding.transientCallbackCount, 0);
    });
  }

  testWidgets(
    'Progress fades Only, Show All, Hide and Show without restarting entry',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(540, 1800);
      addTearDown(tester.view.reset);
      await _mount(tester, home: false);
      await tester.pumpAndSettle();
      final plot = find.byKey(const Key('combined_plot'));
      final initial = _Frame(tester, plot);
      expect(initial.alpha, hasLength(5));
      await _press(tester, 'combined_only_pace');
      await tester.pump(const Duration(milliseconds: 100));
      final halfway = _Frame(tester, plot);
      expect(halfway.clip, isNull);
      expect(halfway.alpha.where((a) => a > 0 && a < 1), hasLength(4));
      expect(halfway.segments, initial.segments);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_Frame(tester, plot).alpha, [1.0]);
      await _press(tester, 'combined_show_all');
      await tester.pump(const Duration(milliseconds: 100));
      expect(_Frame(tester, plot).alpha.where((a) => a < 1), hasLength(4));
      await tester.pumpAndSettle();
      await _press(tester, 'combined_toggle_camera');
      await tester.pump(const Duration(milliseconds: 80));
      final fading = _Frame(tester, plot).alpha.singleWhere((a) => a < 1);
      await _press(tester, 'combined_toggle_camera');
      await tester.pump(const Duration(milliseconds: 40));
      expect(
        _Frame(tester, plot).alpha.singleWhere((a) => a < 1),
        greaterThan(fading),
      );
      await tester.pumpAndSettle();
      expect(_Frame(tester, plot).alpha, initial.alpha);
      expect(_Frame(tester, plot).segments, initial.segments);
    },
  );

  testWidgets('enabling reduced motion completes ongoing reveal and filter', (
    tester,
  ) async {
    await _mount(tester, home: false);
    await _press(tester, 'combined_only_pace');
    await tester.pump(const Duration(milliseconds: 60));
    await _mount(tester, home: false, reduced: true);
    final frame = _Frame(tester, find.byKey(const Key('combined_plot')));
    expect(frame.clip, isNull);
    expect(frame.alpha, [1.0]);
  });
}
