import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/rehearsal_activity.dart';
import 'common_widgets.dart';

class RehearsalActivityPanel extends StatelessWidget {
  const RehearsalActivityPanel({super.key, required this.activity});
  final RehearsalActivity activity;

  static String _duration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60);
    return minutes == 0
        ? '${duration.inSeconds} sec'
        : seconds == 0
        ? '$minutes min'
        : '$minutes min $seconds sec';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              ResponsiveCardGrid(
                minimumCardWidth: 118,
                spacing: 10,
                children: [
                  _ActivityMetric(
                    icon: Icons.history_rounded,
                    label: 'Completed rehearsals',
                    value: '${activity.completedCount}',
                    key: const Key('activity_completed'),
                  ),
                  _ActivityMetric(
                    icon: Icons.schedule_rounded,
                    label: 'Total practice time',
                    value:
                        activity.completedCount > 0 &&
                            activity.durationCount == 0
                        ? 'Unavailable'
                        : _duration(activity.totalDuration),
                    key: const Key('activity_total_time'),
                  ),
                  _ActivityMetric(
                    icon: Icons.timelapse_rounded,
                    label: 'Average duration',
                    value: activity.averageDuration == null
                        ? 'Unavailable'
                        : _duration(activity.averageDuration!),
                    key: const Key('activity_average'),
                  ),
                  _ActivityMetric(
                    icon: Icons.event_repeat_rounded,
                    label: 'Last 7 days',
                    value:
                        '${activity.lastSevenDays} ${activity.lastSevenDays == 1 ? 'rehearsal' : 'rehearsals'}',
                    key: const Key('activity_weekly'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Completed, locally saved student rehearsals only.',
                style: TextStyle(color: mutedText, fontSize: 12),
              ),
              if (activity.durationCount < activity.completedCount) ...[
                const SizedBox(height: 8),
                Text(
                  'Duration is available for ${activity.durationCount} of ${activity.completedCount} rehearsals.',
                  style: const TextStyle(color: mutedText, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      const SectionHeader('Rehearsals by speech type'),
      const SizedBox(height: 10),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (activity.completedCount == 0) ...[
                const Text(
                  'Save a completed rehearsal to see your practice distribution.',
                  style: TextStyle(color: mutedText),
                ),
                const SizedBox(height: 10),
              ],
              for (final (index, type)
                  in RehearsalActivity.speechTypes.indexed) ...[
                if (index > 0) const SizedBox(height: 12),
                _DistributionBar(
                  label: type,
                  count: activity.countsBySpeechType[type]!,
                  total: activity.completedCount,
                  color: const [
                    primaryBlue,
                    accentTeal,
                    Color(0xFF6575A5),
                  ][index],
                ),
              ],
              if (activity.otherCount > 0) ...[
                const SizedBox(height: 12),
                _DistributionBar(
                  label: 'Other saved speech types',
                  count: activity.otherCount,
                  total: activity.completedCount,
                  color: mutedText,
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

class _ActivityMetric extends StatelessWidget {
  const _ActivityMetric({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: pageBackground,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: primaryBlue),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            color: navy,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Text(label, style: const TextStyle(color: mutedText, fontSize: 12)),
      ],
    ),
  );
}

class _DistributionBar extends StatelessWidget {
  const _DistributionBar({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });
  final String label;
  final int count;
  final int total;
  final Color color;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $count of $total completed rehearsals',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$count',
              key: ValueKey('distribution_$label'),
              style: const TextStyle(color: navy, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        if (total > 0) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: count / total,
            minHeight: 7,
            borderRadius: BorderRadius.circular(5),
            backgroundColor: surfaceBorder,
            color: color,
          ),
        ],
      ],
    ),
  );
}
