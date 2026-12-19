import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import 'common_widgets.dart';

/// A compact report link using only the existing verified score projection.
class SavedRehearsalTile extends StatelessWidget {
  const SavedRehearsalTile({
    super.key,
    required this.session,
    required this.onTap,
    this.attemptNumber,
  });

  final PracticeSession session;
  final VoidCallback onTap;
  final int? attemptNumber;

  @override
  Widget build(BuildContext context) {
    final score =
        session.isDemoSession ||
            session.isPrototypeData ||
            session.isIncompleteRehearsal
        ? null
        : session.provisionalOverallScore;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: primaryBlue.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.mic_none_rounded,
                  color: primaryBlue,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.title,
                      style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatDate(session.dateTime)} · ${formatDuration(session.duration)}',
                      style: const TextStyle(color: mutedText, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${session.speechType}${attemptNumber == null ? '' : ' · Attempt $attemptNumber'}${session.isDemoSession ? ' · Demo example' : ''}',
                      style: const TextStyle(
                        color: accentTeal,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      session.isIncompleteRehearsal
                          ? 'Incomplete · Report unavailable'
                          : score == null
                          ? 'Not scored'
                          : 'Provisional score · ${score.toStringAsFixed(2)} / 100',
                      style: TextStyle(
                        color: score == null ? mutedText : primaryBlue,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right_rounded, color: mutedText),
            ],
          ),
        ),
      ),
    );
  }
}
