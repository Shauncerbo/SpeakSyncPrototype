import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/performance_scoring.dart';

class ProvisionalScoringPanel extends StatelessWidget {
  const ProvisionalScoringPanel({super.key, required this.summary});

  final PerformanceScoringSummary summary;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: warningOrange.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.science_outlined, color: warningOrange, size: 21),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Scoring methodology accepted by experts. Measurement accuracy and individual results still require physical-device validation.',
                      style: TextStyle(
                        color: Color(0xFF7A4A00),
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            for (final (index, component) in summary.components.indexed) ...[
              _ScoreExplanation(
                component: component,
                icon: const [
                  Icons.speed_rounded,
                  Icons.chat_bubble_outline_rounded,
                  Icons.accessibility_new_rounded,
                  Icons.center_focus_strong_rounded,
                ][index],
              ),
              const SizedBox(height: 10),
            ],
            _ScoreExplanation(component: summary.overall, overall: true),
            const SizedBox(height: 8),
            ExpansionTile(
              key: const Key('score_calculation_details'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: const Text(
                'How scores are calculated',
                style: TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              children: [
                for (final (index, component) in summary.components.indexed)
                  _ScoreDetails(
                    component: component,
                    weight: const ['25%', '30%', '25%', '20%'][index],
                  ),
                _ScoreDetails(component: summary.overall),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Pace policy: ${summary.policyId}\nFiller policy: ${PerformanceScoringPolicy.fillerId}\nOverall policy: ${PerformanceScoringPolicy.overallId}',
                    style: const TextStyle(
                      color: Color(0xFF617085),
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreExplanation extends StatelessWidget {
  const _ScoreExplanation({
    required this.component,
    this.overall = false,
    this.icon = Icons.insights_rounded,
  });

  final ProvisionalComponentScore component;
  final bool overall;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final available = component.isAvailable;
    final title = Row(
      children: [
        Icon(icon, color: available ? primaryBlue : mutedText, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            component.label,
            style: TextStyle(
              color: navy,
              fontSize: overall ? 17 : 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
    final scoreBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: (available ? accentTeal : const Color(0xFF617085)).withValues(
          alpha: .1,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        available
            ? '${component.score!.toStringAsFixed(2)} / 100'
            : 'Not available',
        style: TextStyle(
          color: available ? accentTeal : const Color(0xFF526174),
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
    return Container(
      key: Key('provisional_score_${_keyPart(component.label)}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: overall ? pageBackground : surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final enlargedText =
                  MediaQuery.textScalerOf(context).scale(1) > 1.3;
              if (constraints.maxWidth < 400 || enlargedText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 7),
                    Align(alignment: Alignment.centerRight, child: scoreBadge),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 10),
                  scoreBadge,
                ],
              );
            },
          ),
          if (available) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: component.score! / 100,
              minHeight: 5,
              backgroundColor: surfaceBorder,
              color: primaryBlue,
              borderRadius: BorderRadius.circular(8),
            ),
          ],
          const SizedBox(height: 6),
          if (component.measurement != 'Not available')
            Text(
              component.measurement,
              style: const TextStyle(
                color: Color(0xFF334155),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (component.category != null) ...[
            const SizedBox(height: 3),
            Text(
              component.category!,
              style: const TextStyle(
                color: primaryBlue,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (component.unavailableReason != null) ...[
            const SizedBox(height: 5),
            Text(
              _shortReason(component.unavailableReason!, overall: overall),
              style: const TextStyle(
                color: Color(0xFF9A4D00),
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _shortReason(String reason, {required bool overall}) {
    final lower = reason.toLowerCase();
    if (lower.contains('interrupted')) return 'Recording was interrupted.';
    if (lower.contains('disabled')) return 'Monitoring was off.';
    if (lower.contains('demo')) return 'Not available for demo data.';
    if (lower.contains('transcript') && lower.contains('required')) {
      return 'A speech transcript is needed.';
    }
    if (lower.contains('duration') && lower.contains('not positive')) {
      return 'Rehearsal duration is unavailable.';
    }
    if (lower.contains('at least') && lower.contains('analysis')) {
      return 'Not enough valid camera analysis.';
    }
    if (overall) return 'A complete, compatible score is needed.';
    if (lower.contains('historical') ||
        lower.contains('legacy') ||
        lower.contains('policy')) {
      return 'A compatible saved score is unavailable.';
    }
    return 'Valid score data is unavailable.';
  }

  static String _keyPart(String label) => label
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
}

class _ScoreDetails extends StatelessWidget {
  const _ScoreDetails({required this.component, this.weight});

  final ProvisionalComponentScore component;
  final String? weight;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${component.label}${weight == null ? '' : ' · $weight'}',
          style: const TextStyle(color: navy, fontWeight: FontWeight.w700),
        ),
        Text(
          component.calculation,
          style: const TextStyle(
            color: Color(0xFF617085),
            fontSize: 12,
            height: 1.4,
          ),
        ),
        if (component.unavailableReason != null)
          Text(
            component.unavailableReason!,
            style: const TextStyle(
              color: Color(0xFF9A4D00),
              fontSize: 12,
              height: 1.35,
            ),
          ),
      ],
    ),
  );
}
