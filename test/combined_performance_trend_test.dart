import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/core/app_theme.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/services/topic_score_trends.dart';
import 'package:speaksync_prototype/widgets/combined_performance_trend.dart';

import 'phase_4d1_overall_scoring_test.dart' as fixture;
import 'phase_4d2_ranking_test.dart' as ranking;

TopicScoreTrends _trends(List<PracticeSession> attempts) => TopicScoreTrends(
  TopicAttemptTracking.groupSessions(attempts, userId: 'uid-a').single,
);

Future<void> _render(
  WidgetTester tester,
  TopicScoreTrends? trends, {

  double scale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: CombinedPerformanceTrend(trends: trends),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _plot = find.byKey(const Key('combined_plot'));
final _selector = find.byKey(const Key('combined_attempt_selector'));

String? _score(WidgetTester tester, TopicScoreMetric metric) => tester
    .widget<Text>(find.byKey(ValueKey('combined_score_${metric.name}')))
    .data;

Future<void> _makeVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Set<(int, double)> _paintedSeries(WidgetTester tester) {
  final canvas = TestRecordingCanvas();
  tester
      .widget<CustomPaint>(_plot)
      .painter!
      .paint(canvas, tester.getSize(_plot));
  return {
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawLine)
        if (call.invocation.positionalArguments[2] case final Paint paint)
          if (paint.strokeWidth >= 2)
            (paint.color.toARGB32(), paint.strokeWidth),
  };
}

void main() {
  Future<void> press(WidgetTester tester, String id) async {
    final target = find.byKey(ValueKey(id));
    await _makeVisible(tester, target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'toggle, isolate, switch and restore do not change measured results',
    (tester) async {
      final trends = _trends([
        ranking.measured('first', 85, 1),
        ranking.measured('second', 95, 2),
      ]);
      await _render(tester, trends);
      final original = _paintedSeries(tester);
      final originalInsights = trends.insights!.overallChange;
      expect(
        find.byKey(const Key('combined_selected_attempt')),
        findsOneWidget,
      );
      await _makeVisible(tester, _plot);
      await tester.tapAt(tester.getTopLeft(_plot) + const Offset(12, 32));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('combined_selected_attempt')))
            .data,
        contains('Attempt 1 · January 1, 2026'),
      );
      expect(_plot, paintsExactlyCountTimes(#drawRRect, 1));
      for (final metric in TopicScoreMetric.values) {
        await press(tester, 'combined_toggle_${metric.name}');
        expect(_paintedSeries(tester), hasLength(4));
        expect(find.text('${metric.label} · Hidden'), findsOneWidget);
        expect(
          _score(tester, metric),
          '${trends.points(metric).first.score!.toStringAsFixed(2)} / 100',
        );
        await press(tester, 'combined_toggle_${metric.name}');
        expect(_paintedSeries(tester), original);
        await press(tester, 'combined_only_${metric.name}');
        expect(_paintedSeries(tester), hasLength(1));
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(ValueKey('combined_toggle_${metric.name}')),
              )
              .onPressed,
          isNull,
        );
        expect(tester.widget<DropdownButton<int>>(_selector).value, 1);
        await press(tester, 'combined_show_all');
        expect(_paintedSeries(tester), original);
      }
      expect(trends.insights!.overallChange, originalInsights);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'visibility is local, including unavailable metrics and real zero',
    (tester) async {
      await _render(
        tester,
        _trends([
          fixture.makeSession(
            ownerUserId: 'uid-a',
            isStoredRehearsal: true,
            goodUs: 0,
            monitorCamera: false,
          ),
        ]),
      );
      await press(tester, 'combined_only_camera');
      expect(find.byKey(const Key('combined_visible_empty')), findsOneWidget);
      expect(
        find.text('${TopicScoreMetric.camera.label} · Hidden'),
        findsNothing,
      );
      expect(_score(tester, TopicScoreMetric.camera), 'Unavailable');
      expect(_score(tester, TopicScoreMetric.posture), '0.00 / 100');
      expect(_plot, paintsExactlyCountTimes(#drawCircle, 0));
      await press(tester, 'combined_only_posture');
      expect(find.byKey(const Key('combined_visible_empty')), findsNothing);
      expect(_score(tester, TopicScoreMetric.posture), '0.00 / 100');
      expect(_plot, paintsExactlyCountTimes(#drawRRect, 1));
      expect(
        find.text('${TopicScoreMetric.camera.label} · Hidden'),
        findsOneWidget,
      );
      expect(_score(tester, TopicScoreMetric.camera), 'Unavailable');
      await press(tester, 'combined_show_all');
      expect(_score(tester, TopicScoreMetric.camera), 'Unavailable');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'filters persist across pages and gaps still break isolated series',
    (tester) async {
      await _render(
        tester,
        _trends([
          ranking.measured('first', 85, 1),
          fixture.makeSession(
            id: 'middle',
            ownerUserId: 'uid-a',
            isStoredRehearsal: true,
            storeOverall: false,
            dateTime: DateTime(2026, 1, 2),
          ),
          for (var day = 3; day <= 9; day++)
            ranking.measured('day-$day', 80 + day.toDouble(), day),
        ]),
      );
      await press(tester, 'combined_only_overall');
      // Pin pre-branding colors independently of the navigation/theme tokens.
      expect(_paintedSeries(tester), {(0xFF101F36, 4.0)});
      await press(tester, 'combined_older');
      expect(_plot, paintsExactlyCountTimes(#drawLine, 6));
      expect(find.text('Attempts 1–3 of 9'), findsOneWidget);
      await _makeVisible(tester, _plot);
      await tester.tapAt(tester.getCenter(_plot));
      await tester.pumpAndSettle();
      expect(_score(tester, TopicScoreMetric.overall), 'Unavailable');
      expect(_score(tester, TopicScoreMetric.pace), '100.00 / 100');
      await press(tester, 'combined_newer');
      expect(_paintedSeries(tester), {(0xFF101F36, 4.0)});
      expect(_score(tester, TopicScoreMetric.overall), '89.00 / 100');
    },
  );

  testWidgets('five distinct series and exact selected scores use chronology', (
    tester,
  ) async {
    final trends = _trends([
      ranking.measured('latest', 95, 2, title: ' public speaking! '),
      ranking.measured('first', 85, 1),
    ]);
    await _render(tester, trends);
    expect(find.text('Combined Performance Trend'), findsOneWidget);
    // Five horizontal grid lines, the selection guide and all five series.
    expect(_plot, paintsExactlyCountTimes(#drawLine, 11));
    expect(_paintedSeries(tester), {
      (0xFF101F36, 4.0),
      (0xFF1762D4, 2.0),
      (0xFF9A4D00, 2.0),
      (0xFF087B73, 2.0),
      (0xFF7840A3, 2.0),
    });
    for (final metric in TopicScoreMetric.values) {
      expect(
        _score(tester, metric),
        '${trends.points(metric).last.score!.toStringAsFixed(2)} / 100',
      );
    }
    expect(_score(tester, TopicScoreMetric.overall), '95.00 / 100');
    await _makeVisible(tester, _plot);
    await tester.tapAt(
      tester.getTopLeft(_plot) + Offset(tester.getSize(_plot).width / 4, 30),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<int>>(_selector).value, 1);
    expect(_score(tester, TopicScoreMetric.overall), '85.00 / 100');
    expect(_score(tester, TopicScoreMetric.posture), '58.00 / 100');
    await _makeVisible(tester, _selector);
    await tester.tap(_selector);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Attempt 2 ·').last);
    await tester.pumpAndSettle();
    expect(_score(tester, TopicScoreMetric.overall), '95.00 / 100');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unavailable middle attempt breaks every line instead of bridging',
    (tester) async {
      await _render(
        tester,
        _trends([
          ranking.measured('first', 85, 1),
          fixture.makeSession(
            id: 'incomplete',
            ownerUserId: 'uid-a',
            isStoredRehearsal: true,
            isIncompleteRehearsal: true,
            dateTime: DateTime(2026, 1, 2),
          ),
          ranking.measured('third', 95, 3),
        ]),
      );
      // Isolated valid points still have markers, but no inter-attempt lines.
      expect(_plot, paintsExactlyCountTimes(#drawLine, 6));
      expect(find.text('A2'), findsOneWidget);
      await _makeVisible(tester, _plot);
      await tester.tapAt(tester.getCenter(_plot));
      await tester.pumpAndSettle();
      for (final metric in TopicScoreMetric.values) {
        expect(_score(tester, metric), 'Unavailable');
      }
      expect(tester.widget<DropdownButton<int>>(_selector).value, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'single attempt distinguishes a genuine zero and unavailable scores',
    (tester) async {
      final trends = _trends([
        fixture.makeSession(
          ownerUserId: 'uid-a',
          isStoredRehearsal: true,
          goodUs: 0,
          monitorCamera: false,
          speechAudioIncomplete: null,
        ),
      ]);
      await _render(tester, trends);
      expect(find.byKey(const Key('combined_single')), findsOneWidget);
      expect(_plot, paintsExactlyCountTimes(#drawLine, 6));
      expect(_score(tester, TopicScoreMetric.posture), '0.00 / 100');
      for (final metric in TopicScoreMetric.values.where(
        (metric) => metric != TopicScoreMetric.posture,
      )) {
        expect(_score(tester, metric), 'Unavailable');
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty and ineligible-only data never paint invented scores', (
    tester,
  ) async {
    await _render(tester, null);
    expect(find.byKey(const Key('combined_empty')), findsOneWidget);
    expect(_plot, findsNothing);
    expect(_selector, findsNothing);
    await _render(
      tester,
      _trends([ranking.measured('temporary', 95, 1, saved: false)]),
    );
    expect(find.byKey(const Key('combined_empty')), findsOneWidget);
    expect(_plot, findsNothing);
    for (final metric in TopicScoreMetric.values) {
      expect(_score(tester, metric), 'Unavailable');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('browse all chronological attempts in bounded windows', (
    tester,
  ) async {
    await _render(
      tester,
      _trends([
        for (var day = 13; day >= 1; day--)
          ranking.measured('attempt-$day', 80 + day.toDouble(), day),
      ]),
    );
    final older = find.byKey(const Key('combined_older'));
    final newer = find.byKey(const Key('combined_newer'));
    expect(find.text('Attempts 8–13 of 13'), findsOneWidget);
    expect(_score(tester, TopicScoreMetric.overall), '93.00 / 100');
    expect(tester.widget<IconButton>(newer).onPressed, isNull);
    await _makeVisible(tester, older);
    await tester.tap(older);
    await tester.pumpAndSettle();
    expect(find.text('Attempts 2–7 of 13'), findsOneWidget);
    expect(_score(tester, TopicScoreMetric.overall), '87.00 / 100');
    await tester.tap(older);
    await tester.pumpAndSettle();
    expect(find.text('Attempt 1 of 13'), findsOneWidget);
    expect(_score(tester, TopicScoreMetric.overall), '81.00 / 100');
    expect(tester.widget<IconButton>(older).onPressed, isNull);
    await tester.tap(newer);
    await tester.pumpAndSettle();
    await tester.tap(newer);
    await tester.pumpAndSettle();
    expect(find.text('Attempts 8–13 of 13'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'light graph on a dark device fits narrow large-text and landscape layouts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      final trends = _trends([
        for (var day = 1; day <= 6; day++)
          ranking.measured('attempt-$day', 80 + day.toDouble(), day),
      ]);
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.dark;
      addTearDown(
        tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      await _render(tester, trends, scale: 1.8);
      await _makeVisible(tester, _plot);
      expect(Theme.of(tester.element(_plot)).brightness, Brightness.light);
      expect(_paintedSeries(tester), {
        (0xFF101F36, 4.0),
        (0xFF1762D4, 2.0),
        (0xFF9A4D00, 2.0),
        (0xFF087B73, 2.0),
        (0xFF7840A3, 2.0),
      });
      await _makeVisible(tester, _selector);
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(740, 320);
      await tester.pumpAndSettle();
      await _makeVisible(tester, _plot);
      expect(tester.takeException(), isNull);
    },
  );
}
