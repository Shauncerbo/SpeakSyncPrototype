import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Shared visual sequence for setup, device checks and the camera preview.
class PracticeStepIndicator extends StatelessWidget {
  const PracticeStepIndicator({
    super.key,
    required this.step,
    this.dark = false,
  });
  final int step;
  final bool dark;

  static const _labels = ['Speech Details', 'Monitoring', 'Readiness'];

  @override
  Widget build(BuildContext context) {
    final current = dark ? cyanAccent : primaryBlue;
    final inactive = dark ? const Color(0xFFBDD0E2) : mutedText;
    return Semantics(
      label: 'Step $step of 3: ${_labels[step - 1]}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step $step of 3',
            style: TextStyle(
              color: current,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _labels.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: i < step
                              ? current
                              : dark
                              ? const Color(0xFF36526D)
                              : surfaceBorder,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        _labels[i],
                        style: TextStyle(
                          color: i == step - 1 ? current : inactive,
                          fontSize: 11,
                          fontWeight: i == step - 1
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
