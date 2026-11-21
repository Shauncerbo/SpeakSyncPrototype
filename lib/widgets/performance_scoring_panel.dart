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
                      'Provisional Scores use researcher-designed criteria that are not yet academically validated.',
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
            for (final component in summary.components) ...[
              _ScoreExplanation(component: component),
              const Divider(height: 1),
            ],
            _ScoreExplanation(component: summary.overall, overall: true),
            const SizedBox(height: 8),
            Text(
              'Scoring policy: ${summary.policyId}',
              style: const TextStyle(color: Color(0xFF617085), fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreExplanation extends StatelessWidget {
  const _ScoreExplanation({required this.component, this.overall = false});

  final ProvisionalComponentScore component;
  final bool overall;

  @override
  Widget build(BuildContext context) {
    final available = component.isAvailable;
    final title = Text(
      component.label,
      style: TextStyle(
        color: navy,
        fontSize: overall ? 17 : 15,
        fontWeight: FontWeight.w900,
      ),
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
            ? '${component.score!.toStringAsFixed(1)} / 100'
            : 'Not available',
        style: TextStyle(
          color: available ? accentTeal : const Color(0xFF526174),
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
    return Padding(
      key: Key('provisional_score_${_keyPart(component.label)}'),
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final enlargedText =
                  MediaQuery.textScalerOf(context).scale(1) > 1.3;
              if (constraints.maxWidth < 320 || enlargedText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, const SizedBox(height: 7), scoreBadge],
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
          const SizedBox(height: 6),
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
              'Table 7 category: ${component.category}',
              style: const TextStyle(
                color: primaryBlue,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 5),
          Text(
            component.calculation,
            style: const TextStyle(
              color: Color(0xFF617085),
              fontSize: 12,
              height: 1.4,
            ),
          ),
          if (component.unavailableReason != null) ...[
            const SizedBox(height: 5),
            Text(
              component.unavailableReason!,
              style: const TextStyle(
                color: warningOrange,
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

  static String _keyPart(String label) => label
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
}
