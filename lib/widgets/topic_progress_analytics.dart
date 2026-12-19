import 'package:flutter/material.dart';

import '../core/app_theme.dart';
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
    final best = group.bestAttempt;
    final points = trends.points(_metric);
    final available = points.where((point) => point.score != null).length;
    final hasAnyScore = TopicScoreMetric.values.any(
      (metric) => trends.points(metric).any((point) => point.score != null),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (best != null)
          InfoBanner(
            icon: Icons.emoji_events_outlined,
            title: 'Best Attempt: Attempt ${group.attemptNumberFor(best.id)}',
            message:
                '${best.rankableOverallScore!.toStringAsFixed(2)} / 100 provisional Overall Score · ${formatDate(best.dateTime)}',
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
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final metric in TopicScoreMetric.values)
              ChoiceChip(
                key: ValueKey('progress_metric_${metric.name}'),
                label: Text(metric.shortLabel),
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
          ],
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
                          'Showing latest 6 of ${points.length} attempts',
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
                    for (final point
                        in (_showAll || points.length <= 6
                            ? points
                            : points.sublist(points.length - 6)))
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
                              ? 'Show latest 6 attempts'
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
        const SectionHeader('First to latest'),
        const SizedBox(height: 6),
        Text(
          points.length < 2
              ? 'Rehearse this topic again to compare scores.'
              : 'Attempt 1 vs Attempt ${points.length}. Only comparable scores have a change value.',
          style: const TextStyle(color: mutedText, fontSize: 13),
        ),
        const SizedBox(height: 10),
        if (!hasAnyScore)
          const InfoBanner(
            icon: Icons.insights_outlined,
            title: 'No comparable scores yet',
            message:
                'Available saved component scores and changes will appear here.',
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  for (final (index, metric)
                      in TopicScoreMetric.values.indexed) ...[
                    if (index > 0) const Divider(height: 20),
                    _ScoreComparison(
                      metric: metric,
                      points: trends.points(metric),
                      change: trends.change(metric),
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
            '${delta.abs() < .005 ? '<0.01' : '+${delta.toStringAsFixed(2)}'} pts · Higher score',
          )
        : (
            Icons.trending_down,
            warningOrange,
            '${delta.abs() < .005 ? '<0.01' : delta.toStringAsFixed(2)} pts · Lower score',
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
