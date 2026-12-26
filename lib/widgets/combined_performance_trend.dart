import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/topic_score_trends.dart';
import 'common_widgets.dart';
import 'trend_attempt_axis.dart';
import 'trend_canvas.dart';

/// Presentation only: all values and chronological gaps come from the same
/// eligibility-aware series used by the existing individual charts.
class CombinedPerformanceTrend extends StatefulWidget {
  const CombinedPerformanceTrend({super.key, required this.trends});

  final TopicScoreTrends? trends;

  @override
  State<CombinedPerformanceTrend> createState() =>
      _CombinedPerformanceTrendState();
}

class _CombinedPerformanceTrendState extends State<CombinedPerformanceTrend> {
  static const _pageSize = 6;
  int _pagesBack = 0;
  int? _selectedAttempt;
  TopicScoreTrends? _source;
  int _start = -1, _end = -1;
  Map<TopicScoreMetric, List<TopicScorePoint>> _window = const {};

  // Selection and visibility do not create new data. Parent rebuilds may
  // supply an equivalent projection; retain equal immutable slices then too.
  Map<TopicScoreMetric, List<TopicScorePoint>> _windowFor(
    TopicScoreTrends? source,
    int start,
    int end,
  ) {
    if (identical(_source, source) && _start == start && _end == end) {
      return _window;
    }
    _source = source;
    _start = start;
    _end = end;
    final next = <TopicScoreMetric, List<TopicScorePoint>>{};
    var changed = false;
    for (final metric in TopicScoreMetric.values) {
      final values =
          source?.points(metric).sublist(start, end) ??
          const <TopicScorePoint>[];
      final last = _window[metric];
      if (last != null && sameTrendWindow(last, values)) {
        next[metric] = last;
      } else {
        changed = true;
        next[metric] = List.unmodifiable(values);
      }
    }
    if (changed) _window = Map.unmodifiable(next);
    return _window;
  }

  // Graph presentation only. Never remove values from the analytics projection.
  Set<TopicScoreMetric> _visible = TopicScoreMetric.values.toSet();

  @override
  Widget build(BuildContext context) {
    final trends = widget.trends;
    final count = trends?.points(TopicScoreMetric.overall).length ?? 0;
    final end = (count - _pagesBack * _pageSize).clamp(0, count);
    // If records change while viewing an older window, return to the latest
    // available window instead of attempting to index a deleted record.
    final windowEnd = end == 0 ? count : end;
    final start = (windowEnd - _pageSize).clamp(0, windowEnd);
    final series = _windowFor(trends, start, windowEnd);
    final points = series[TopicScoreMetric.overall]!;
    final selected = points.any((p) => p.attemptNumber == _selectedAttempt)
        ? _selectedAttempt!
        : points.isEmpty
        ? 0
        : points.last.attemptNumber;
    final selectedIndex = points.indexWhere((p) => p.attemptNumber == selected);
    final anyScore = series.values.any(
      (values) => values.any((point) => point.score != null),
    );
    final scoreAttempts = [
      for (var i = 0; i < points.length; i++)
        if (_visible.any((metric) => series[metric]![i].score != null)) i,
    ].length;
    const colors = _seriesColors;
    const muted = mutedText;
    const heading = navy;
    const border = surfaceBorder;

    void select(int attempt) => setState(() => _selectedAttempt = attempt);
    void browse(int pagesBack) => setState(() {
      _pagesBack = pagesBack;
      _selectedAttempt = null;
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Combined Performance Trend'),
        const SizedBox(height: 10),
        Card(
          key: const Key('combined_performance_trend'),
          child: Padding(
            padding: UiStyle.cardPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Compare all five performance scores out of 100.',
                  style: UiStyle.caption,
                ),
                UiStyle.headingGap,
                if (points.isEmpty)
                  Text(
                    'Save a completed rehearsal to start your combined trend.',
                    key: const Key('combined_empty'),
                    style: TextStyle(color: muted),
                  )
                else ...[
                  const Text(
                    'Tap a metric to hide or show its line. Use Only to isolate it.',
                    style: UiStyle.caption,
                  ),
                  const SizedBox(height: 8),
                  for (final metric in TopicScoreMetric.values)
                    _SeriesLegend(
                      metric: metric,
                      color: colors[metric]!,
                      visible: _visible.contains(metric),
                      onToggle:
                          _visible.length == 1 && _visible.contains(metric)
                          ? null
                          : () => setState(() {
                              _visible = _visible.contains(metric)
                                  ? ({..._visible}..remove(metric))
                                  : {..._visible, metric};
                            }),
                      onOnly: () => setState(() => _visible = {metric}),
                    ),
                  TextButton.icon(
                    key: const Key('combined_show_all'),
                    onPressed: _visible.length == TopicScoreMetric.values.length
                        ? null
                        : () => setState(
                            () => _visible = TopicScoreMetric.values.toSet(),
                          ),
                    icon: const Icon(Icons.layers_outlined),
                    label: const Text('Show all five'),
                  ),
                  const SizedBox(height: 8),
                  if (count > _pageSize) ...[
                    Row(
                      children: [
                        IconButton(
                          key: const Key('combined_older'),
                          tooltip: 'Older attempts',
                          onPressed: start > 0
                              ? () =>
                                    browse((count - windowEnd) ~/ _pageSize + 1)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Text(
                            windowEnd - start == 1
                                ? 'Attempt $windowEnd of $count'
                                : 'Attempts ${start + 1}–$windowEnd of $count',
                            textAlign: TextAlign.center,
                            style: UiStyle.caption,
                          ),
                        ),
                        IconButton(
                          key: const Key('combined_newer'),
                          tooltip: 'Newer attempts',
                          onPressed: windowEnd < count
                              ? () => browse(
                                  ((count - windowEnd) ~/ _pageSize - 1).clamp(
                                    0,
                                    count,
                                  ),
                                )
                              : null,
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (anyScore) ...[
                    _TrendPlot(
                      series: series,
                      visible: _visible,
                      colors: colors,
                      selectedIndex: selectedIndex,
                      gridColor: border,
                      onSelected: select,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Rehearsal attempts · Tap the graph to inspect scores.',
                      style: UiStyle.caption,
                    ),
                    if (scoreAttempts == 0)
                      const Text(
                        'No scores for the visible metrics on this page. Show all five to check the others.',
                        key: Key('combined_visible_empty'),
                        style: UiStyle.caption,
                      ),
                    if (scoreAttempts == 1) ...[
                      const SizedBox(height: 8),
                      Text(
                        'One attempt has eligible scores in this view. More eligible attempts are needed to show change.',
                        key: const Key('combined_single'),
                        style: UiStyle.caption,
                      ),
                    ],
                  ] else
                    Text(
                      'No eligible scores in these attempts. Missing scores are unavailable, not zero.',
                      key: const Key('combined_empty'),
                      style: TextStyle(color: muted),
                    ),
                  const Divider(height: 20),
                  Semantics(
                    liveRegion: true,
                    excludeSemantics: true,
                    label: [
                      'Selected attempt $selected, ${formatDate(points[selectedIndex].date)}',
                      for (final metric in TopicScoreMetric.values)
                        '${metric.label}: ${series[metric]![selectedIndex].score?.toStringAsFixed(2) ?? "Unavailable"}${_visible.contains(metric) ? "" : ", hidden on graph"}',
                    ].join('. '),
                    child: Text(
                      'Attempt ${points[selectedIndex].attemptNumber} · ${formatDate(points[selectedIndex].date)}',
                      key: const Key('combined_selected_attempt'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  for (final metric in TopicScoreMetric.values) ...[
                    const SizedBox(height: 8),
                    _ExactScore(
                      metric: metric,
                      visible: _visible.contains(metric),
                      color: colors[metric]!,
                      score: series[metric]![selectedIndex].score,
                    ),
                  ],
                  UiStyle.headingGap,
                  Text(
                    'Inspect an attempt',
                    style: TextStyle(
                      color: heading,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      key: const Key('combined_attempt_selector'),
                      value: selected,
                      isExpanded: true,
                      itemHeight: null,
                      dropdownColor: Theme.of(context).colorScheme.surface,
                      items: [
                        for (final point in points)
                          DropdownMenuItem(
                            value: point.attemptNumber,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'Attempt ${point.attemptNumber} · ${formatDate(point.date)}',
                                style: TextStyle(color: heading, fontSize: 13),
                              ),
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) select(value);
                      },
                    ),
                  ),
                  const Text(
                    'Gaps mean a score is unavailable. Hidden lines still have their saved values listed. Equal scores can overlap.',
                    style: UiStyle.caption,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

const _seriesColors = {
  TopicScoreMetric.overall: MetricInk.overall,
  TopicScoreMetric.pace: MetricInk.pace,
  TopicScoreMetric.fillers: MetricInk.filler,
  TopicScoreMetric.posture: MetricInk.posture,
  TopicScoreMetric.camera: MetricInk.camera,
};

class _SeriesLegend extends StatelessWidget {
  const _SeriesLegend({
    required this.metric,
    required this.color,
    required this.visible,
    required this.onToggle,
    required this.onOnly,
  });
  final TopicScoreMetric metric;
  final Color color;
  final bool visible;
  final VoidCallback? onToggle;
  final VoidCallback onOnly;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          button: true,
          selected: visible,
          enabled: onToggle != null,
          label: '${metric.label}, ${visible ? "visible" : "hidden"} on graph',
          hint: onToggle == null
              ? 'At least one line must stay visible'
              : visible
              ? 'Hide line'
              : 'Show line',
          onTap: onToggle,
          excludeSemantics: true,
          child: OutlinedButton(
            key: ValueKey('combined_toggle_${metric.name}'),
            style: OutlinedButton.styleFrom(
              foregroundColor: color,
              backgroundColor: visible ? color.withValues(alpha: .06) : surface,
              side: BorderSide(
                color: visible ? color.withValues(alpha: .55) : surfaceBorder,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: const Size(48, 48),
            ),
            onPressed: onToggle,
            child: Row(
              children: [
                if (visible)
                  CustomPaint(
                    size: const Size(24, 16),
                    painter: _LegendPainter(metric, color),
                  )
                else
                  const Icon(
                    Icons.visibility_off_outlined,
                    color: mutedText,
                    size: 20,
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    metric.label,
                    style: UiStyle.caption.copyWith(
                      color: visible ? color : mutedText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(width: 4),
      Semantics(
        button: true,
        label: 'Show only ${metric.label}',
        excludeSemantics: true,
        onTap: onOnly,
        child: TextButton(
          key: ValueKey('combined_only_${metric.name}'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(48, 48),
          ),
          onPressed: onOnly,
          child: const Text(
            'Only',
            style: TextStyle(color: primaryBlue, fontSize: 13),
          ),
        ),
      ),
    ],
  );
}

class _ExactScore extends StatelessWidget {
  const _ExactScore({
    required this.visible,
    required this.metric,
    required this.color,
    required this.score,
  });
  final TopicScoreMetric metric;
  final Color color;
  final double? score;
  final bool visible;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 3,
    children: [
      Text(
        visible ? metric.label : '${metric.label} · Hidden',
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: metric == TopicScoreMetric.overall
              ? FontWeight.w800
              : FontWeight.w600,
        ),
      ),
      Text(
        score == null ? 'Unavailable' : '${score!.toStringAsFixed(2)} / 100',
        key: ValueKey('combined_score_${metric.name}'),
        style: UiStyle.measurement.copyWith(
          color: score == null ? mutedText : color,
        ),
      ),
    ],
  );
}

class _TrendPlot extends StatelessWidget {
  const _TrendPlot({
    required this.series,
    required this.visible,
    required this.colors,
    required this.selectedIndex,
    required this.gridColor,
    required this.onSelected,
  });
  final Map<TopicScoreMetric, List<TopicScorePoint>> series;
  final Set<TopicScoreMetric> visible;
  final Map<TopicScoreMetric, Color> colors;
  final int selectedIndex;
  final Color gridColor;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final points = series[TopicScoreMetric.overall]!;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final height = 168.0 + (scale - 1).clamp(0, 3) * 24;
    const labelStyle = UiStyle.chartLabel;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 30 * scale,
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final score in [100, 75, 50, 25, 0])
                Text('$score', style: labelStyle),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTapUp: (details) {
                    final index =
                        (details.localPosition.dx /
                                constraints.maxWidth *
                                points.length)
                            .floor()
                            .clamp(0, points.length - 1);
                    onSelected(points[index].attemptNumber);
                  },
                  child: Semantics(
                    label:
                        'Combined line graph, scores from zero to one hundred. Use Inspect an attempt to read exact values.',
                    child: SizedBox(
                      height: height,
                      width: double.infinity,
                      child: TrendCanvas(
                        plotKey: const Key('combined_plot'),
                        selectedIndex: selectedIndex,
                        visible: visible,
                        painter: (motion) => _CombinedPainter(
                          series: series,
                          motion: motion,
                          colors: colors,
                          selectedIndex: selectedIndex,
                          gridColor: gridColor,
                          padding: 10 * scale,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TrendAttemptAxis(points: points, selectedIndex: selectedIndex),
            ],
          ),
        ),
      ],
    );
  }
}

double _stroke(TopicScoreMetric metric) =>
    metric == TopicScoreMetric.overall ? 4 : 2;

void _marker(
  Canvas canvas,
  Offset center,
  TopicScoreMetric metric,
  Color color,
) {
  final paint = Paint()..color = color;
  final x = center.dx;
  final y = center.dy;
  switch (metric) {
    case TopicScoreMetric.overall:
      canvas.drawCircle(
        center,
        6,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    case TopicScoreMetric.pace:
      canvas.drawCircle(center, 3, paint);
    case TopicScoreMetric.fillers:
      canvas.drawRect(
        Rect.fromCenter(center: center, width: 6, height: 6),
        paint,
      );
    case TopicScoreMetric.posture:
      canvas.drawPath(
        Path()
          ..moveTo(x, y - 4)
          ..lineTo(x - 4, y + 3)
          ..lineTo(x + 4, y + 3)
          ..close(),
        paint,
      );
    case TopicScoreMetric.camera:
      canvas.drawPath(
        Path()
          ..moveTo(x, y - 4)
          ..lineTo(x + 4, y)
          ..lineTo(x, y + 4)
          ..lineTo(x - 4, y)
          ..close(),
        paint,
      );
  }
}

class _LegendPainter extends CustomPainter {
  const _LegendPainter(this.metric, this.color);
  final TopicScoreMetric metric;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawLine(
      Offset(0, center.dy),
      Offset(size.width, center.dy),
      Paint()
        ..color = color
        ..strokeWidth = _stroke(metric),
    );
    _marker(canvas, center, metric, color);
  }

  @override
  bool shouldRepaint(covariant _LegendPainter oldDelegate) =>
      metric != oldDelegate.metric || color != oldDelegate.color;
}

class _CombinedPainter extends CustomPainter {
  _CombinedPainter({
    required this.series,
    required this.motion,
    required this.colors,
    required this.selectedIndex,
    required this.gridColor,
    required this.padding,
  }) : super(repaint: motion.repaint);
  final Map<TopicScoreMetric, List<TopicScorePoint>> series;
  final TrendMotion motion;
  final Map<TopicScoreMetric, Color> colors;
  final int selectedIndex;
  final Color gridColor;
  final double padding;

  @override
  void paint(Canvas canvas, Size size) {
    final count = series[TopicScoreMetric.overall]!.length;
    if (count == 0 || size.isEmpty) return;
    final plotHeight = size.height - 2 * padding;
    double x(int index) => size.width * (index + .5) / count;
    double y(double score) => padding + (100 - score) / 100 * plotHeight;
    for (final value in [0.0, 25.0, 50.0, 75.0, 100.0]) {
      canvas.drawLine(
        Offset(0, y(value)),
        Offset(size.width, y(value)),
        Paint()..color = gridColor,
      );
    }
    motion.paintReveal(canvas, size, () {
      for (var column = 0; column < count; column++) {
        final emphasis = motion.emphasis(column);
        if (emphasis == 0) continue;
        final selectedX = x(column);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(selectedX, size.height / 2),
              width: (size.width / count).clamp(0.0, 28.0),
              height: size.height,
            ),
            const Radius.circular(7),
          ),
          Paint()..color = MetricInk.pace.withValues(alpha: .09 * emphasis),
        );
        canvas.drawLine(
          Offset(selectedX, 0),
          Offset(selectedX, size.height),
          Paint()
            ..color = MetricInk.pace.withValues(alpha: .78 * emphasis)
            ..strokeWidth = 1.8,
        );
      }
      // Draw the thicker overall line underneath the thinner component lines;
      // its ring remains visible when series share the same value.
      for (final metric in TopicScoreMetric.values) {
        final opacity = motion.opacity(metric);
        if (opacity == 0) continue;
        final tint = colors[metric]!.withValues(alpha: opacity);
        final values = series[metric]!;
        final line = Paint()
          ..color = tint
          ..strokeWidth = _stroke(metric)
          ..strokeCap = StrokeCap.round;
        Offset? previous;
        for (final (index, point) in values.indexed) {
          final score = point.score;
          if (score == null) {
            previous = null; // Missing values are gaps, never zeros or bridges.
            continue;
          }
          final position = Offset(x(index), y(score));
          if (previous != null) canvas.drawLine(previous, position, line);
          previous = position;
        }
      }
      for (final metric in TopicScoreMetric.values) {
        final opacity = motion.opacity(metric);
        if (opacity == 0) continue;
        final tint = colors[metric]!.withValues(alpha: opacity);
        for (final (index, point) in series[metric]!.indexed) {
          if (point.score case final double score) {
            final point = Offset(x(index), y(score));
            final strength = motion.emphasis(index) * opacity;
            if (strength > 0) {
              canvas.drawCircle(
                point,
                8,
                Paint()..color = surface.withValues(alpha: strength),
              );
              canvas.drawCircle(
                point,
                8,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2
                  ..color = colors[metric]!.withValues(alpha: strength),
              );
            }
            _marker(canvas, point, metric, tint);
          }
        }
      }
    });
  }

  @override
  bool shouldRepaint(covariant _CombinedPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.series != series ||
      oldDelegate.colors != colors ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.padding != padding;
}
