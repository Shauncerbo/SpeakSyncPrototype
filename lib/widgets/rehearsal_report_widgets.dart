import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import 'common_widgets.dart';

/// Shared presentation for completed and reopened reports. Scores are read
/// through the session's existing eligibility checks, never inferred here.
class RehearsalReportSummary extends StatelessWidget {
  const RehearsalReportSummary({super.key, required this.session});

  final PracticeSession session;

  @override
  Widget build(BuildContext context) {
    final score = session.provisionalOverallScore;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              session.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _detail(
                  Icons.calendar_today_outlined,
                  formatDate(session.dateTime),
                ),
                _detail(
                  Icons.schedule_rounded,
                  formatDuration(session.duration),
                ),
                _detail(Icons.record_voice_over_outlined, session.speechType),
                _detail(
                  Icons.language_rounded,
                  session.languageMode == 'Automatic'
                      ? 'Recognition: Automatic'
                      : session.languageMode,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: pageBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: surfaceBorder),
              ),
              child: Column(
                children: [
                  const Text(
                    'OVERALL PERFORMANCE SCORE',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: mutedText,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (score == null)
                    const Column(
                      children: [
                        Icon(
                          Icons.insights_outlined,
                          size: 42,
                          color: mutedText,
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Not scored',
                          style: TextStyle(
                            color: navy,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    )
                  else if (MediaQuery.textScalerOf(context).scale(1) <= 1.3)
                    ScoreRing(score: score)
                  else ...[
                    Text(
                      score.toStringAsFixed(2),
                      style: Theme.of(context).textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    const Text('out of 100'),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    session.isDemoSession
                        ? 'Demo example, not student results'
                        : score == null
                        ? 'Measured feedback · Overall unavailable'
                        : 'Performance score · Measurement accuracy requires device testing',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: mutedText,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: mutedText),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(color: mutedText, fontSize: 13),
        ),
      ),
    ],
  );
}

class VisualMeasurementCards extends StatelessWidget {
  const VisualMeasurementCards({super.key, required this.session});
  final PracticeSession session;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _VisualMeasurement(
        icon: Icons.accessibility_new_rounded,
        label: 'Acceptable posture time',
        percentage: session.measuredPosturePercentage,
        description: !session.monitorBodyLanguage
            ? 'Monitoring off for this rehearsal'
            : session.postureAnalysisUnavailable
            ? 'Not enough visible pose data'
            : 'Fraction of visible pose time · prototype thresholds',
      ),
      const SizedBox(height: 10),
      _VisualMeasurement(
        icon: Icons.center_focus_strong_rounded,
        label: 'Estimated camera-facing time',
        percentage: session.measuredAttentionPercentage,
        description: !session.monitorCameraAttention
            ? 'Monitoring off for this rehearsal'
            : session.measuredAttentionPercentage == null
            ? 'Unavailable — insufficient valid face analysis'
            : 'Percentage of valid face-analysis time, not eye contact',
      ),
    ],
  );
}

class _VisualMeasurement extends StatelessWidget {
  const _VisualMeasurement({
    required this.icon,
    required this.label,
    required this.percentage,
    required this.description,
  });
  final IconData icon;
  final String label;
  final int? percentage;
  final String description;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: primaryBlue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              percentage == null ? 'Unavailable' : '$percentage%',
              style: TextStyle(
                color: percentage == null ? mutedText : navy,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (percentage != null) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: percentage! / 100,
              minHeight: 6,
              borderRadius: BorderRadius.circular(8),
              color: accentTeal,
              backgroundColor: surfaceBorder,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(color: mutedText, fontSize: 13, height: 1.4),
          ),
        ],
      ),
    ),
  );
}

class RehearsalTranscriptCard extends StatelessWidget {
  const RehearsalTranscriptCard({super.key, required this.transcript});
  final String transcript;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.notes_rounded, color: primaryBlue),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Recognized speech',
                  style: TextStyle(color: navy, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          SelectionArea(
            child: Text(
              transcript,
              style: const TextStyle(color: navy, height: 1.7, fontSize: 15),
            ),
          ),
        ],
      ),
    ),
  );
}
