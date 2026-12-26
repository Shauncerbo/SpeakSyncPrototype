import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/topic_score_trends.dart';

/// Keep the label centers aligned with the painter's equally spaced columns.
/// Turn long labels vertically instead of shrinking the user's text size.
class TrendAttemptAxis extends StatelessWidget {
  const TrendAttemptAxis({
    super.key,
    required this.points,
    required this.selectedIndex,
  });
  final List<TopicScorePoint> points;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(12);
      final digits = points.last.attemptNumber.toString().length;
      final cell = constraints.maxWidth / points.length;
      final rotate = cell < (digits + 1) * scale * .72 + 4;
      // At extreme zoom the inspection controls retain the full number.
      if (rotate && cell < scale * 1.2) {
        return Text(
          'Selected: A${points[selectedIndex].attemptNumber}',
          style: UiStyle.chartLabel,
        );
      }
      return Row(
        children: [
          for (final (index, point) in points.indexed)
            Expanded(
              child: Center(
                child: RotatedBox(
                  quarterTurns: rotate ? 3 : 0,
                  child: Text(
                    'A${point.attemptNumber}',
                    style: UiStyle.chartLabel.copyWith(
                      color: index == selectedIndex ? navy : mutedText,
                      fontWeight: index == selectedIndex
                          ? FontWeight.w900
                          : FontWeight.w500,
                      decoration: index == selectedIndex
                          ? TextDecoration.underline
                          : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
