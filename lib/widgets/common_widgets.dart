import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import '../services/script_comparison_service.dart';

class SpeakSyncLogo extends StatelessWidget {
  const SpeakSyncLogo({
    super.key,
    this.size = 64,
    this.showName = true,
    this.light = false,
  });

  final double size;
  final bool showName;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final mark = Image.asset(
      light
          ? 'assets/branding/speaksync_symbol.png'
          : 'assets/branding/speaksync_logo.png',
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      // Share one decoded thumbnail across light headers.
      cacheWidth: light ? null : 436,
      excludeFromSemantics: true,
    );
    return Semantics(
      label: 'SpeakSync logo',
      image: true,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: size,
            height: light ? size * 606 / 684 : size,
            // Trim only the transparent margin of the original tile.
            child: light
                ? mark
                : ClipRect(child: Transform.scale(scale: 1.24, child: mark)),
          ),
          if (showName) ...[
            const SizedBox(width: 10),
            Flexible(
              child: SpeakSyncWordmark(size: size * .46, light: light),
            ),
          ],
        ],
      ),
    );
  }
}

class SpeakSyncWordmark extends StatelessWidget {
  const SpeakSyncWordmark({super.key, required this.size, this.light = false});

  final double size;
  final bool light;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text.rich(
      TextSpan(
        text: 'Speak',
        children: [
          TextSpan(
            text: 'Sync',
            style: TextStyle(color: light ? brightTeal : accentTeal),
          ),
        ],
      ),
      semanticsLabel: 'SpeakSync',
      maxLines: 1,
      style: TextStyle(
        color: light ? surface : navy,
        fontSize: size,
        fontWeight: FontWeight.w900,
        letterSpacing: -size * .032,
        height: 1.1,
      ),
    ),
  );
}

class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 28),
    this.maxWidth = 720,
  });

  final Widget child;
  final EdgeInsets padding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Centers short content but keeps it reachable on short/landscape viewports.
class ScrollableCenter extends StatelessWidget {
  const ScrollableCenter({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}

/// Indeterminate loading is announced without continuously animating when
/// the system's reduced-motion preference is enabled.
class AppLoadingIndicator extends StatelessWidget {
  const AppLoadingIndicator({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (MediaQuery.disableAnimationsOf(context))
          const Icon(Icons.hourglass_top_rounded, color: primaryBlue, size: 30)
        else
          const SizedBox.square(
            dimension: 30,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        UiStyle.headingGap,
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: mutedText),
        ),
      ],
    ),
  );
}

/// Equal-width cards with content-driven row heights, not fixed aspect ratios.
class ResponsiveCardGrid extends StatelessWidget {
  const ResponsiveCardGrid({
    super.key,
    required this.children,
    this.columns = 2,
    this.spacing = 12,
    this.minimumCardWidth = 140,
  });
  final List<Widget> children;
  final int columns;
  final double spacing;
  final double minimumCardWidth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final count =
          ((constraints.maxWidth + spacing) /
                  (minimumCardWidth * textScale + spacing))
              .floor()
              .clamp(1, columns);
      return Column(
        children: [
          for (var start = 0; start < children.length; start += count) ...[
            if (start > 0) SizedBox(height: spacing),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < count; index++) ...[
                    if (index > 0) SizedBox(width: spacing),
                    Expanded(
                      child: start + index < children.length
                          ? children[start + index]
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Text(title, style: UiStyle.sectionHeading);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (trailing != null &&
            constraints.maxWidth < 400 &&
            MediaQuery.textScalerOf(context).scale(14) > 14) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              Align(alignment: Alignment.centerRight, child: trailing),
            ],
          );
        }
        return Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: UiStyle.measurement.copyWith(fontSize: 20),
              ),
            ),
            if (trailing case final Widget trailing) trailing,
          ],
        );
      },
    );
  }
}

class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = primaryBlue,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = color;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: UiStyle.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accent, size: 22),
                  ),
                  const Spacer(),
                  if (onTap != null)
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: Color(0xFF9AA8B8),
                      size: 13,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: navy,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(label, style: TextStyle(color: mutedText)),
            ],
          ),
        ),
      ),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.color = primaryBlue,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final accent = color;
    return Container(
      padding: UiStyle.cardPadding,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: .18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: statusTextColor(color),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 3),
                Text(message, style: const TextStyle(height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ScriptComparisonSummary extends StatelessWidget {
  const ScriptComparisonSummary({
    super.key,
    required this.documentName,
    required this.result,
  });

  final String? documentName;
  final ScriptComparisonResult result;
  List<String> get omittedPortions => result.omittedPortions;
  List<String> get addedPortions => result.addedPortions;
  List<String> get differentlyDeliveredPortions =>
      result.differentlyDeliveredPortions;

  @override
  Widget build(BuildContext context) {
    final hasDifferences =
        omittedPortions.isNotEmpty ||
        addedPortions.isNotEmpty ||
        differentlyDeliveredPortions.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Reference Script Comparison'),
        const SizedBox(height: 6),
        Text(
          documentName == null
              ? 'Compared with your typed reference script.'
              : 'Compared with $documentName.',
          style: const TextStyle(color: Color(0xFF617085), fontSize: 13),
        ),
        UiStyle.headingGap,
        const InfoBanner(
          icon: Icons.rule_rounded,
          title: 'Script adherence only',
          message:
              'This compares wording, not content quality. Transcription may miss words or fillers. Coverage does not affect your overall score.',
          color: accentTeal,
        ),
        UiStyle.headingGap,
        if (!result.isAvailable)
          InfoBanner(
            icon: Icons.info_outline_rounded,
            title: 'Script comparison unavailable',
            message: result.unavailableReason,
            color: warningOrange,
          )
        else ...[
          Card(
            child: Padding(
              padding: UiStyle.cardPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Script Coverage: ${result.coverage!.toStringAsFixed(1)}%',
                    key: const Key('script_coverage'),
                    style: const TextStyle(
                      color: navy,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${result.matchedReferenceWords} matched words / ${result.totalReferenceWords} total script words',
                    style: const TextStyle(color: Color(0xFF617085)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (!hasDifferences)
            const InfoBanner(
              icon: Icons.check_circle_outline_rounded,
              title: 'Script wording matched',
              message:
                  'No meaningful omissions, additions, or wording differences were identified.',
              color: successGreen,
            )
          else ...[
            _ScriptDifferenceGroup(
              icon: Icons.remove_circle_outline_rounded,
              title: 'Omitted Portions',
              emptyMessage: 'No omitted portions identified.',
              portions: omittedPortions,
              color: warningOrange,
            ),
            const SizedBox(height: 10),
            _ScriptDifferenceGroup(
              icon: Icons.add_circle_outline_rounded,
              title: 'Added Portions',
              emptyMessage: 'No added portions identified.',
              portions: addedPortions,
              color: primaryBlue,
            ),
            const SizedBox(height: 10),
            _ScriptDifferenceGroup(
              icon: Icons.compare_arrows_rounded,
              title: 'Different Wording',
              emptyMessage: 'No changed portions identified.',
              portions: differentlyDeliveredPortions,
              color: accentTeal,
            ),
          ],
        ],
      ],
    );
  }
}

class _ScriptDifferenceGroup extends StatelessWidget {
  const _ScriptDifferenceGroup({
    required this.icon,
    required this.title,
    required this.emptyMessage,
    required this.portions,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String emptyMessage;
  final List<String> portions;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: UiStyle.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${portions.length}',
                  style: TextStyle(
                    color: statusTextColor(color),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (portions.isEmpty)
              Text(
                emptyMessage,
                style: const TextStyle(color: Color(0xFF617085)),
              )
            else
              ...portions.map(
                (portion) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          portion,
                          style: const TextStyle(
                            color: Color(0xFF334155),
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    this.isChecking = false,
    this.isPending = false,
    this.isSuccessful = true,
  });
  final IconData icon;
  final String title;
  final String status;
  final bool isChecking;
  final bool isPending;
  final bool isSuccessful;
  @override
  Widget build(BuildContext context) {
    final color = isChecking
        ? primaryBlue
        : isPending
        ? mutedText
        : isSuccessful
        ? successGreen
        : errorRed;
    final indicator = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isChecking && !MediaQuery.disableAnimationsOf(context))
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Icon(
            isChecking
                ? Icons.hourglass_top_rounded
                : isPending
                ? Icons.more_horiz_rounded
                : isSuccessful
                ? Icons.check_circle_rounded
                : Icons.error_outline_rounded,
            color: color,
            size: 20,
          ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            status,
            style: TextStyle(
              color: statusTextColor(color),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
    final avatar = CircleAvatar(
      backgroundColor: accentTeal.withValues(alpha: .1),
      foregroundColor: accentTeal,
      child: Icon(icon),
    );
    final heading = Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w700),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(14) > 17) {
          return Card(
            child: Padding(
              padding: UiStyle.cardPadding,
              child: Row(
                children: [
                  avatar,
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [heading, const SizedBox(height: 8), indicator],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Card(
          child: ListTile(
            minTileHeight: 72,
            leading: avatar,
            title: heading,
            trailing: SizedBox(width: 110, child: indicator),
          ),
        );
      },
    );
  }
}

/// The same valid-interval coverage explanation on new and saved reports.
class VisualCoverageBanner extends StatelessWidget {
  const VisualCoverageBanner({super.key, required this.session});
  final PracticeSession session;

  @override
  Widget build(BuildContext context) {
    String display(double? coverage) =>
        coverage == null ? 'Unavailable' : '${coverage.toStringAsFixed(1)}%';
    return InfoBanner(
      icon: Icons.visibility_outlined,
      title: 'Visual analysis coverage',
      message:
          'Posture: ${display(session.postureCoverage)} · Camera: ${display(session.cameraCoverage)} of rehearsal time. Low coverage can limit how representative the score is.',
    );
  }
}

class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 150});
  final double? score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = score == null ? const Color(0xFF617085) : accentTeal;
    return Semantics(
      label: score == null
          ? 'Overall score not available'
          : 'Performance score $score out of 100',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: size,
              height: size,
              child: CircularProgressIndicator(
                value: score == null ? 0 : score! / 100,
                strokeWidth: 12,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: const Color(0xFFE4EAF2),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  score == null ? '—' : score!.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: size * .23,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    color: navy,
                  ),
                ),
                Text(
                  score == null ? 'Not scored' : 'out of 100',
                  style: const TextStyle(color: Color(0xFF617085)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String formatDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

String formatDate(DateTime date) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}
