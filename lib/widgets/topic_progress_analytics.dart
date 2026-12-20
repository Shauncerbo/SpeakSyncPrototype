import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import '../services/topic_attempt_tracking.dart';
import '../services/topic_score_trends.dart';
import 'common_widgets.dart';

class TopicProgressAnalytics extends StatefulWidget {
  const TopicProgressAnalytics({super.key, required this.group});
  final TopicAttemptGroup group;

  @override
  State<TopicProgressAnalytics> createState() => _TopicProgressAnalyticsState();
}

class _TopicProgressAnalyticsState extends State<TopicProgressAnalytics> {
  TopicScoreMetric _metric = TopicScoreMetric.overall;
  bool _showAll = false;
  late TopicScoreTrends _trends;

  @override
  void initState() {
    super.initState();
    _trends = TopicScoreTrends(widget.group);
  }

  @override
  void didUpdateWidget(TopicProgressAnalytics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.group, widget.group)) {
      _trends = TopicScoreTrends(widget.group);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final trends = _trends;
    final completed = group.completedAttempts;
    if (completed.length == 1) {
      final baseline = completed.single;
      return _PerformanceBaseline(
        session: baseline,
        attemptNumber: group.attemptNumberFor(baseline.id),
        trends: trends,
      );
    }
    if (completed.isEmpty) {
      return const InfoBanner(
        icon: Icons.insights_outlined,
        title: 'No saved completed attempts',
        message:
            'Complete and save a rehearsal to establish a performance baseline. Incomplete, demo and temporary records are not used for analytics.',
      );
    }
    final best = group.bestAttempt;
    final points = trends.points(_metric);
    final available = points.where((point) => point.score != null).length;
    // Keep the most recent valid point visible even when the latest six
    // chronological records are all unavailable. Never invent a zero score.
    final lastValidIndex = points.lastIndexWhere(
      (point) => point.score != null,
    );
    final windowEnd =
        points.length > 6 &&
            lastValidIndex >= 0 &&
            lastValidIndex < points.length - 6
        ? lastValidIndex + 1
        : points.length;
    final windowStart = (windowEnd - 6).clamp(0, points.length);
    final shownPoints = _showAll || points.length <= 6
        ? points
        : points.sublist(windowStart, windowEnd);
    final comparisonMetrics = TopicScoreMetric.values.where((metric) {
      final values = trends.points(metric);
      return values.first.score != null || values.last.score != null;
    }).toList();
    final unavailableMetrics = TopicScoreMetric.values
        .where((metric) => !comparisonMetrics.contains(metric))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (best != null)
          InfoBanner(
            icon: Icons.emoji_events_outlined,
            title: 'Best Attempt: Attempt ${group.attemptNumberFor(best.id)}',
            message:
                '${best.rankableOverallScore!.toStringAsFixed(2)} / 100 provisional Overall Score · ${formatDate(best.dateTime)}${group.bestAttemptTieNote == null ? '' : '\n${group.bestAttemptTieNote}'}',
            color: accentTeal,
          )
        else
          InfoBanner(
            icon: Icons.info_outline,
            title: 'Ranking unavailable',
            message: group.rankedAttempts.length == 1
                ? 'Complete another eligible attempt to compare overall scores.'
                : 'At least two eligible saved attempts with valid overall scores are needed.',
          ),
        const SizedBox(height: 22),
        const SectionHeader('Performance trends'),
        const SizedBox(height: 6),
        const Text(
          'Provisional scores out of 100, using eligible saved measurements. Missing scores are not zero. Overall scores require ranking eligibility; limited visual coverage may affect comparisons.',
          style: TextStyle(color: mutedText, fontSize: 13),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >=
                440 * MediaQuery.textScalerOf(context).scale(1);
            final rows = wide
                ? [TopicScoreMetric.values]
                : [
                    TopicScoreMetric.values.take(3).toList(),
                    TopicScoreMetric.values.skip(3).toList(),
                  ];
            return Column(
              children: [
                for (final row in rows) ...[
                  Row(
                    children: [
                      for (final metric in row)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: ChoiceChip(
                              key: ValueKey('progress_metric_${metric.name}'),
                              label: Text(
                                metric.shortLabel,
                                textAlign: TextAlign.center,
                              ),
                              showCheckmark: false,
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              selected: _metric == metric,
                              selectedColor: primaryBlue.withValues(alpha: .12),
                              labelStyle: TextStyle(
                                color: _metric == metric ? primaryBlue : navy,
                                fontWeight: FontWeight.w700,
                              ),
                              onSelected: (_) => setState(() {
                                _metric = metric;
                                _showAll = false;
                              }),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 140),
          child: Card(
            key: ValueKey(_metric),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _metric.label,
                    style: const TextStyle(
                      color: navy,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$available of ${points.length} attempts have an eligible score',
                    style: const TextStyle(color: mutedText, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  if (available == 0)
                    const Text(
                      'No eligible scores yet. Save a rehearsal with the required valid measurements to see this trend.',
                      style: TextStyle(color: mutedText),
                    )
                  else ...[
                    if (points.length > 6 && !_showAll)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Showing attempts ${shownPoints.first.attemptNumber}–${shownPoints.last.attemptNumber} of ${points.length}',
                          style: const TextStyle(
                            color: mutedText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (available == 1)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'One score is available. Complete another eligible attempt to see a trend.',
                          style: TextStyle(color: mutedText, fontSize: 12),
                        ),
                      ),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '0',
                          style: TextStyle(color: mutedText, fontSize: 12),
                        ),
                        Text(
                          '100',
                          style: TextStyle(color: mutedText, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final point in shownPoints)
                      _ScoreBar(
                        key: ValueKey(
                          'trend_${_metric.name}_${point.attemptNumber}',
                        ),
                        point: point,
                      ),
                    if (points.length > 6)
                      TextButton(
                        onPressed: () => setState(() => _showAll = !_showAll),
                        child: Text(
                          _showAll
                              ? 'Show fewer attempts'
                              : 'Show all ${points.length} attempts',
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader('Performance Changes'),
        const SizedBox(height: 6),
        Text(
          'Attempt 1 vs Attempt ${points.length}. Only comparable scores have a change value.',
          style: const TextStyle(color: mutedText, fontSize: 13),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                for (final (index, metric) in comparisonMetrics.indexed) ...[
                  if (index > 0) const Divider(height: 20),
                  _ScoreComparison(
                    metric: metric,
                    points: trends.points(metric),
                    change: trends.change(metric),
                  ),
                ],
                if (unavailableMetrics.isNotEmpty) ...[
                  if (comparisonMetrics.isNotEmpty) const Divider(height: 20),
                  Text(
                    'Scores unavailable at both endpoints: ${unavailableMetrics.map((metric) => metric.shortLabel).join(', ')}.',
                    style: const TextStyle(color: mutedText, fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        TopicDeliveryChanges(
          key: PageStorageKey((
            'progress_delivery',
            group.ownerUserId,
            group.key,
          )),
          comparisons: group.savedDeliveryComparisons,
        ),
        const SizedBox(height: 22),
        _PerformanceInsightsPanel(insights: trends.insights),
      ],
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({super.key, required this.point});
  final TopicScorePoint point;

  @override
  Widget build(BuildContext context) {
    final score = point.score;
    return Semantics(
      container: true,
      label:
          'Attempt ${point.attemptNumber}, ${formatDate(point.date)}, ${score == null ? 'score unavailable' : '${score.toStringAsFixed(2)} out of 100'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Attempt ${point.attemptNumber}',
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  score == null ? 'Unavailable' : score.toStringAsFixed(2),
                  style: TextStyle(
                    color: score == null ? mutedText : primaryBlue,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            Text(
              formatDate(point.date),
              style: const TextStyle(color: mutedText, fontSize: 11),
            ),
            if (score != null) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: score / 100,
                minHeight: 9,
                borderRadius: BorderRadius.circular(6),
                backgroundColor: surfaceBorder,
                color: primaryBlue,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _signedPoints(double value) {
  if (value == 0) return '0.00';
  final sign = value > 0 ? '+' : '−';
  final magnitude = value.abs();
  return '$sign${magnitude < .005 ? '<0.01' : magnitude.toStringAsFixed(2)}';
}

class _PerformanceBaseline extends StatelessWidget {
  const _PerformanceBaseline({
    required this.session,
    required this.attemptNumber,
    required this.trends,
  });
  final PracticeSession session;
  final int attemptNumber;
  final TopicScoreTrends trends;

  String _score(TopicScoreMetric metric) {
    final score = trends.points(metric)[attemptNumber - 1].score;
    return score == null
        ? 'Score unavailable'
        : '${score.toStringAsFixed(2)} / 100';
  }

  @override
  Widget build(BuildContext context) {
    final speechAvailable = session.speechAudioIncomplete != true;
    final wpm = speechAvailable && session.monitorPace
        ? session.speakingPace.wordsPerMinute
        : null;
    final fillers = session.fillerAnalysis;
    final rate = speechAvailable && session.monitorFillers
        ? fillers.perMinute
        : null;
    final measurements = <TopicScoreMetric, String?>{
      TopicScoreMetric.pace: wpm == null
          ? null
          : '${wpm.toStringAsFixed(1)} WPM',
      TopicScoreMetric.fillers: rate == null
          ? null
          : '${fillers.total} occurrences · ${rate.toStringAsFixed(2)} per min',
      TopicScoreMetric.posture: session.measuredPosturePercentage == null
          ? null
          : '${session.measuredPosturePercentage}% acceptable posture',
      TopicScoreMetric.camera: session.measuredAttentionPercentage == null
          ? null
          : '${session.measuredAttentionPercentage}% facing the camera',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Performance Baseline'),
        const SizedBox(height: 6),
        Text(
          'Attempt $attemptNumber · ${formatDate(session.dateTime)} · Provisional scores',
          style: const TextStyle(color: mutedText, fontSize: 13),
        ),
        if (session.speechAudioIncomplete == null) ...[
          const SizedBox(height: 6),
          const Text(
            'Recording completeness was not recorded. Speech measurements are historical and not comparable for ranking.',
            style: TextStyle(color: mutedText, fontSize: 12),
          ),
        ],
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final metric in TopicScoreMetric.values) ...[
                  if (metric != TopicScoreMetric.overall)
                    const Divider(height: 20),
                  Text(
                    metric.label,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _score(metric),
                    key: ValueKey('baseline_${metric.name}'),
                    style: const TextStyle(
                      color: navy,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (metric != TopicScoreMetric.overall)
                    Text(
                      measurements[metric] ?? 'Measurement unavailable',
                      style: const TextStyle(color: mutedText, fontSize: 13),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Complete another rehearsal of this topic to compare your available performance measurements. Ranking requires at least two eligible overall scores.',
          style: TextStyle(color: mutedText, height: 1.4),
        ),
      ],
    );
  }
}

/// Raw delivery changes are distinct from the numerical scoring components.
class TopicDeliveryChanges extends StatelessWidget {
  const TopicDeliveryChanges({
    super.key,
    required this.comparisons,
    this.initiallyExpanded = false,
  });
  final List<TopicMetricComparison> comparisons;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        title: const Text(
          'Delivery measurements',
          style: TextStyle(color: navy, fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'First-to-latest WPM, fillers and visual measurements',
          style: TextStyle(color: mutedText, fontSize: 12),
        ),
        children: [
          if (comparisons.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: Text(
                'Comparable final measurements are unavailable for these attempts.',
                style: TextStyle(color: mutedText),
              ),
            ),
          for (final comparison in comparisons)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _DeliveryChange(comparison: comparison),
            ),
        ],
      ),
    ),
  );
}

class _DeliveryChange extends StatelessWidget {
  const _DeliveryChange({required this.comparison});
  final TopicMetricComparison comparison;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (comparison.trend) {
      TopicMetricTrend.improved => (Icons.trending_up_rounded, accentTeal),
      TopicMetricTrend.declined => (Icons.trending_down_rounded, warningOrange),
      TopicMetricTrend.unchanged => (Icons.trending_flat_rounded, mutedText),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                comparison.label,
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${comparison.firstValue} → ${comparison.latestValue}',
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                comparison.summary,
                style: const TextStyle(color: mutedText, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PerformanceInsightsPanel extends StatelessWidget {
  const _PerformanceInsightsPanel({required this.insights});
  final TopicPerformanceInsights? insights;
  @override
  Widget build(BuildContext context) {
    final result = insights;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Performance Insights'),
        const SizedBox(height: 10),
        if (result == null)
          const InfoBanner(
            icon: Icons.insights_outlined,
            title: 'Insights unavailable',
            message:
                'Comparable overall and all four component scores are required at both endpoints.',
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_signedPoints(result.overallChange)} points overall',
                    key: const Key('insight_overall_change'),
                    style: const TextStyle(
                      color: navy,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Weighted contributions to the observed score change',
                    style: TextStyle(color: mutedText, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  for (final entry in result.contributions.entries) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${entry.key.shortLabel} (${(TopicPerformanceInsights.weights[entry.key]! * 100).round()}%)',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _signedPoints(entry.value),
                          key: ValueKey('contribution_${entry.key.name}'),
                          style: TextStyle(
                            color: entry.value > 0
                                ? accentTeal
                                : entry.value < 0
                                ? statusTextColor(warningOrange)
                                : mutedText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  const Divider(),
                  Text(
                    result.largestPositive.isEmpty
                        ? 'No component contributed a positive change.'
                        : 'Largest positive contribution: ${result.largestPositive.map((metric) => metric.shortLabel).join(', ')}.',
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    result.declined.isEmpty
                        ? 'No component score declined.'
                        : 'Lower component scores: ${result.declined.map((metric) => metric.shortLabel).join(', ')}.',
                    style: const TextStyle(color: mutedText, height: 1.4),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'These contributions describe observed differences, not their causes. Values are rounded for display only.',
                    style: TextStyle(color: mutedText, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ScoreComparison extends StatelessWidget {
  const _ScoreComparison({
    required this.metric,
    required this.points,
    required this.change,
  });
  final TopicScoreMetric metric;
  final List<TopicScorePoint> points;
  final double? change;

  @override
  Widget build(BuildContext context) {
    final delta = change;
    final (icon, color, description) = delta == null
        ? (Icons.remove_circle_outline, mutedText, 'Comparison unavailable')
        : delta == 0
        ? (Icons.trending_flat, mutedText, '0.00 pts · Unchanged')
        : delta > 0
        ? (
            Icons.trending_up,
            accentTeal,
            '${_signedPoints(delta)} pts · Improved',
          )
        : (
            Icons.trending_down,
            warningOrange,
            '${_signedPoints(delta)} pts · Declined',
          );
    String display(double? score) => score?.toStringAsFixed(2) ?? 'Unavailable';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          metric.label,
          style: const TextStyle(color: navy, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              'First: ${display(points.first.score)}',
              style: const TextStyle(color: mutedText, fontSize: 13),
            ),
            Text(
              'Latest: ${display(points.last.score)}',
              style: const TextStyle(
                color: navy,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                description,
                style: TextStyle(
                  color: statusTextColor(color),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
