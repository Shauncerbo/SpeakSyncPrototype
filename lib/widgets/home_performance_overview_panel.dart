import 'package:flutter/material.dart';
import 'trend_attempt_axis.dart';
import 'trend_canvas.dart';

import '../core/app_theme.dart';
import '../services/home_performance_overview.dart';
import '../services/topic_score_trends.dart';
import 'common_widgets.dart';

/// Compact, read-only presentation of the saved-score projection for Home.
class HomePerformanceOverviewPanel extends StatelessWidget {
  const HomePerformanceOverviewPanel({
    super.key,
    required this.overview,
    required this.onViewProgress,
  });

  final HomePerformanceOverview overview;
  final VoidCallback onViewProgress;

  @override
  Widget build(BuildContext context) {
    final latest = overview.latest;
    final topic = latest == null
        ? null
        : '${latest.title.trim().isEmpty ? 'Untitled topic' : latest.title.trim()} · ${latest.speechType}';
    final overall = overview.scoreFor(TopicScoreMetric.overall);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Performance Overview'),
        UiStyle.headingGap,
        Card(
          key: const Key('home_performance_overview'),
          child: Padding(
            padding: UiStyle.cardPadding,
            child: latest == null
                ? _EmptyOverview(
                    icon: Icons.insights_outlined,
                    title: 'No saved performance scores yet',
                    message:
                        'Complete and save a rehearsal to see your performance scores here.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Latest · Attempt ${overview.attemptNumber}',
                        style: TextStyle(
                          color: primaryBlue,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        topic!,
                        style: TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(formatDate(latest.dateTime), style: UiStyle.caption),
                      const SizedBox(height: 16),
                      _OverallOverview(score: overall),
                      const SizedBox(height: 14),
                      Divider(height: 1, color: surfaceBorder),
                      const SizedBox(height: 14),
                      for (final metric in TopicScoreMetric.values.skip(1)) ...[
                        _ComponentBar(
                          metric: metric,
                          score: overview.scoreFor(metric),
                        ),
                        if (metric != TopicScoreMetric.camera)
                          UiStyle.headingGap,
                      ],
                      UiStyle.headingGap,
                      Text(
                        'Scores are out of 100. Missing measurements are not zero.',
                        style: UiStyle.caption,
                      ),
                    ],
                  ),
          ),
        ),
        UiStyle.sectionGap,
        const SectionHeader('Recent Performance Trend'),
        UiStyle.headingGap,
        Card(
          key: const Key('home_performance_trend'),
          child: Padding(
            padding: UiStyle.cardPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (topic != null) ...[
                  Text(
                    topic,
                    style: TextStyle(color: navy, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Overall Performance Score · Eligible attempts only',
                    style: UiStyle.caption,
                  ),
                  const SizedBox(height: 14),
                ],
                if (overview.recentOverallPoints.isEmpty)
                  _EmptyOverview(
                    icon: Icons.show_chart_rounded,
                    title: 'No eligible overall scores yet',
                    message: latest == null
                        ? 'Save a rehearsal with valid measurements to start tracking your trend.'
                        : 'Save an eligible attempt of this topic to see its score trend.',
                  )
                else ...[
                  _RecentTrendChart(
                    key: ValueKey((
                      latest?.ownerUserId,
                      latest?.title,
                      latest?.speechType,
                      latest?.id,
                    )),
                    points: overview.recentOverallPoints,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    overview.recentOverallPoints.length == 1
                        ? 'One eligible score is available. Complete another eligible attempt to see a trend.'
                        : 'Showing the latest ${overview.recentOverallPoints.length} eligible attempts in chronological order. Unavailable scores are skipped.',
                    style: UiStyle.caption,
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('home_view_detailed_progress'),
                    onPressed: onViewProgress,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryBlue,
                      side: BorderSide(color: surfaceBorder),
                    ),
                    icon: const Icon(Icons.insights_outlined),
                    label: const Text('View Detailed Progress'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _OverallOverview extends StatelessWidget {
  const _OverallOverview({required this.score});
  final double? score;

  @override
  Widget build(BuildContext context) {
    const heading = navy;
    const muted = mutedText;
    final available = score != null;
    final circle = available
        ? Semantics(
            label: '${score!.toStringAsFixed(2)} out of 100',
            excludeSemantics: true,
            child: SizedBox.square(
              dimension: 110,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CircularProgressIndicator(
                      key: const Key('home_overall_ring'),
                      value: score! / 100,
                      strokeWidth: 9,
                      strokeCap: StrokeCap.round,
                      color: accentTeal,
                      backgroundColor: surfaceBorder,
                    ),
                  ),
                  Padding(
                    padding: UiStyle.cardPadding,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            score!.toStringAsFixed(2),
                            style: TextStyle(
                              color: heading,
                              fontWeight: FontWeight.w900,
                              fontSize: 24,
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('out of 100', style: UiStyle.chartLabel),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
        : Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: surfaceBorder.withValues(alpha: .5),
            ),
            child: Icon(Icons.insights_outlined, color: muted, size: 32),
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        circle,
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Latest Overall Performance Score',
                style: TextStyle(
                  color: heading,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              if (!available) ...[
                const SizedBox(height: 4),
                Text(
                  'Unavailable',
                  key: const Key('home_overall_unavailable'),
                  style: TextStyle(color: muted, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  'Requires all valid component scores.',
                  style: UiStyle.caption,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ComponentBar extends StatelessWidget {
  const _ComponentBar({required this.metric, required this.score});
  final TopicScoreMetric metric;
  final double? score;

  @override
  Widget build(BuildContext context) {
    const accent = MetricInk.pace;
    final value = score == null
        ? 'Unavailable'
        : '${score!.toStringAsFixed(2)} / 100';
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          '${metric.label}: ${score == null ? 'Unavailable' : '${score!.toStringAsFixed(2)} out of 100'}',
      child: Column(
        key: ValueKey('home_component_${metric.name}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 3,
            children: [
              Text(
                metric.label,
                style: TextStyle(
                  color: navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                value,
                style: UiStyle.measurement.copyWith(
                  color: score == null ? mutedText : accent,
                ),
              ),
            ],
          ),
          if (score != null) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              key: ValueKey('home_component_bar_${metric.name}'),
              value: score! / 100,
              minHeight: 7,
              borderRadius: BorderRadius.circular(4),
              color: accent,
              backgroundColor: surfaceBorder,
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyOverview extends StatelessWidget {
  const _EmptyOverview({
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: primaryBlue, size: 25),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: navy, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(message, style: UiStyle.caption),
          ],
        ),
      ),
    ],
  );
}

class _RecentTrendChart extends StatefulWidget {
  const _RecentTrendChart({super.key, required this.points});
  final List<TopicScorePoint> points;

  @override
  State<_RecentTrendChart> createState() => _RecentTrendChartState();
}

class _RecentTrendChartState extends State<_RecentTrendChart> {
  int? _selection;
  late List<TopicScorePoint> _points;

  @override
  void initState() {
    super.initState();
    _points = widget.points;
  }

  @override
  void didUpdateWidget(_RecentTrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!sameTrendWindow(_points, widget.points)) _points = widget.points;
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final index = points.indexWhere((p) => p.attemptNumber == _selection);
    final selectedIndex = index < 0 ? points.length - 1 : index;
    final selected = points[selectedIndex];
    void select(int attempt) => setState(() => _selection = attempt);
    const line = MetricInk.pace;
    final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final axisWidth = 30 * textScale;
    final chartHeight = 126.0 + (textScale - 1).clamp(0, 3) * 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: axisWidth,
              height: chartHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final label in ['100', '50', '0'])
                    Text(label, style: UiStyle.chartLabel),
                ],
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) => GestureDetector(
                      excludeFromSemantics: true,
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (event) {
                        final i =
                            (event.localPosition.dx /
                                    constraints.maxWidth *
                                    points.length)
                                .floor()
                                .clamp(0, points.length - 1);
                        select(points[i].attemptNumber);
                      },
                      child: SizedBox(
                        width: double.infinity,
                        height: chartHeight,
                        child: TrendCanvas(
                          plotKey: const Key('home_trend_chart'),
                          selectedIndex: selectedIndex,
                          painter: (motion) => _TrendLinePainter(
                            motion: motion,
                            points: points,
                            selectedIndex: selectedIndex,
                            lineColor: line,
                            gridColor: surfaceBorder,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TrendAttemptAxis(
                    points: points,
                    selectedIndex: selectedIndex,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (skipsAttempts(points)) ...[
          const Text(
            'Dashed lines skip attempts without an eligible Overall score.',
            key: Key('home_skipped_attempts'),
            style: UiStyle.caption,
          ),
          const SizedBox(height: 8),
        ],
        Semantics(
          liveRegion: true,
          child: Text(
            'Attempt ${selected.attemptNumber} · ${formatDate(selected.date)}\nOverall: ${selected.score!.toStringAsFixed(2)} / 100',
            key: const Key('home_selected_attempt'),
            style: UiStyle.measurement,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Select an attempt to inspect its score.',
          style: UiStyle.caption,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final point in points)
              Semantics(
                label:
                    'Attempt ${point.attemptNumber}, ${formatDate(point.date)}, ${point.score!.toStringAsFixed(2)} out of 100',
                selected: point == selected,
                button: true,
                onTap: () => select(point.attemptNumber),
                excludeSemantics: true,
                child: OutlinedButton(
                  key: ValueKey('home_trend_attempt_${point.attemptNumber}'),
                  onPressed: () => select(point.attemptNumber),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: point == selected ? line : surface,
                    side: const BorderSide(color: line),
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  child: Text(
                    'A${point.attemptNumber} · ${point.score!.toStringAsFixed(2)}',
                    style: UiStyle.chartLabel.copyWith(
                      color: point == selected ? Colors.white : line,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

bool skipsAttempts(List<TopicScorePoint> points) {
  for (var i = 1; i < points.length; i++) {
    if (points[i].attemptNumber != points[i - 1].attemptNumber + 1) return true;
  }
  return false;
}

/// Fixed 0–100 axis; actual eligible overall scores only. No interpolation of
/// unavailable attempts, synthetic points or extra charting dependency.
class _TrendLinePainter extends CustomPainter {
  _TrendLinePainter({
    required this.motion,
    required this.points,
    required this.selectedIndex,
    required this.lineColor,
    required this.gridColor,
  }) : super(repaint: motion.repaint);
  final TrendMotion motion;
  final List<TopicScorePoint> points;
  final int selectedIndex;
  final Color lineColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.isEmpty) return;
    const padding = 8.0;
    final plotHeight = size.height - 2 * padding;
    double y(double score) => padding + (100 - score) / 100 * plotHeight;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final score in [0.0, 50.0, 100.0]) {
      canvas.drawLine(
        Offset(0, y(score)),
        Offset(size.width, y(score)),
        gridPaint,
      );
    }
    final positions = [
      for (final (index, point) in points.indexed)
        Offset(size.width * (index + .5) / points.length, y(point.score!)),
    ];
    motion.paintReveal(canvas, size, () {
      for (final (index, focus) in positions.indexed) {
        final emphasis = motion.emphasis(index);
        if (emphasis == 0) continue;
        canvas.drawLine(
          Offset(focus.dx, 0),
          Offset(focus.dx, size.height),
          Paint()
            ..color = MetricInk.overall.withValues(alpha: .65 * emphasis)
            ..strokeWidth = 1.8,
        );
      }
      final stroke = Paint()
        ..color = lineColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < positions.length; i++) {
        final start = positions[i - 1];
        final end = positions[i];
        if (points[i].attemptNumber == points[i - 1].attemptNumber + 1) {
          canvas.drawLine(start, end, stroke);
        } else {
          // Partition only the connector. No score or marker is created in the gap.
          final delta = end - start;
          final dashes = (delta.distance / 9).ceil().clamp(2, 100);
          for (var j = 0; j < dashes; j++) {
            canvas.drawLine(
              start + delta * (j / dashes),
              start + delta * ((j + .5) / dashes),
              stroke,
            );
          }
        }
      }
      for (final (index, focus) in positions.indexed) {
        final emphasis = motion.emphasis(index);
        if (emphasis == 0) continue;
        canvas.drawCircle(
          focus,
          7,
          Paint()..color = surface.withValues(alpha: emphasis),
        );
        canvas.drawCircle(
          focus,
          7,
          Paint()
            ..color = MetricInk.overall.withValues(alpha: emphasis)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      final pointPaint = Paint()..color = lineColor;
      for (final point in positions) {
        canvas.drawCircle(point, 4, pointPaint);
      }
    });
  }

  @override
  bool shouldRepaint(covariant _TrendLinePainter oldDelegate) =>
      oldDelegate.motion != motion ||
      !sameTrendWindow(oldDelegate.points, points) ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor;
}
