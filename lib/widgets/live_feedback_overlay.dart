import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/camera_framing.dart';
import '../services/posture_warning_controller.dart';

/// Silent, in-preview feedback. Persistent warnings are supplied by the existing
/// warning controllers; speech events retain the rehearsal's short timeout.
class LiveFeedbackOverlay extends StatelessWidget {
  const LiveFeedbackOverlay({
    super.key,
    required this.enabled,
    required this.visualEnabled,
    required this.monitorBodyLanguage,
    required this.monitorCameraAttention,
    required this.faceWarning,
    required this.faceMissingWarning,
    required this.postureWarning,
    required this.framingWarning,
    this.temporaryMessage,
    this.temporaryColor = primaryBlue,
    this.temporaryIcon = Icons.info_outline_rounded,
    this.systemMessage,
    this.systemColor = primaryBlue,
    this.systemIcon = Icons.info_outline_rounded,
  });

  final bool enabled;
  final bool visualEnabled;
  final bool monitorBodyLanguage;
  final bool monitorCameraAttention;
  final ValueListenable<bool> faceWarning;
  final ValueListenable<PostureWarningType?> faceMissingWarning;
  final ValueListenable<PostureWarningType?> postureWarning;
  final ValueListenable<CameraFramingState?> framingWarning;
  final String? temporaryMessage;
  final Color temporaryColor;
  final IconData temporaryIcon;
  // Operational notices are independent of performance-monitoring settings.
  final String? systemMessage;
  final Color systemColor;
  final IconData systemIcon;

  @override
  Widget build(BuildContext context) {
    if (!enabled && systemMessage == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: Listenable.merge([
        faceWarning,
        faceMissingWarning,
        postureWarning,
        framingWarning,
      ]),
      builder: (context, child) {
        final cards = <_Notice>[];
        if (systemMessage != null) {
          cards.add(
            _card(
              'system_rehearsal_alert',
              systemMessage!,
              systemIcon,
              color: systemColor,
            ),
          );
        }
        var missing = false;
        if (enabled && visualEnabled && monitorCameraAttention) {
          missing = faceMissingWarning.value != null;
          if (faceWarning.value && !missing) {
            cards.add(
              _card(
                'face_attention_warning',
                'Please face the camera',
                Icons.face_rounded,
              ),
            );
          }
        }
        if (enabled && visualEnabled && monitorBodyLanguage) {
          if (postureWarning.value == PostureWarningType.adjustPosture) {
            cards.add(
              _card(
                'persistent_posture_warning',
                'Adjust your posture',
                Icons.accessibility_new_rounded,
              ),
            );
          }
          missing =
              missing ||
              postureWarning.value == PostureWarningType.positionYourself ||
              framingWarning.value == CameraFramingState.unavailable;
          final message = switch (framingWarning.value) {
            CameraFramingState.tooClose => 'Move farther from the camera',
            CameraFramingState.tooFar => 'Move closer to the camera',
            _ => null,
          };
          if (message != null) {
            cards.add(
              _card(
                'camera_framing_warning',
                message,
                Icons.fit_screen_rounded,
              ),
            );
          }
        }
        // Missing face/body landmarks share one instruction, not duplicate cards.
        if (missing) {
          cards.add(
            _card(
              'missing_landmarks_warning',
              'Position yourself in the camera view',
              Icons.center_focus_weak_rounded,
            ),
          );
        }
        if (enabled && temporaryMessage != null) {
          cards.add(
            _card(
              'temporary_rehearsal_alert',
              temporaryMessage!,
              temporaryIcon,
              color: temporaryColor,
            ),
          );
        }
        if (cards.isEmpty) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            // Reserve space for the mic meter. Never hide an operational
            // problem behind a scrollable stack of coaching alerts.
            final maxHeight = math.max(
              36.0,
              math.min(220.0, constraints.maxHeight - 76),
            );
            return Stack(
              children: [
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                  child: Center(
                    child: ConstrainedBox(
                      key: const Key('live_feedback_overlay'),
                      constraints: BoxConstraints(
                        maxWidth: 360,
                        maxHeight: maxHeight,
                      ),
                      child: _fitNotices(
                        context,
                        cards,
                        math.min(360.0, constraints.maxWidth - 16),
                        maxHeight,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _fitNotices(
    BuildContext context,
    List<_Notice> cards,
    double width,
    double height,
  ) {
    const style = TextStyle(
      color: Colors.white,
      fontSize: 14,
      height: 1.2,
      fontWeight: FontWeight.w600,
    );
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    double measure(String message) {
      painter.text = TextSpan(
        text: message,
        style: style.merge(
          DefaultTextStyle.of(context).style.copyWith(
            fontSize: 14,
            height: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      painter.layout(maxWidth: math.max(1, width - 44));
      return math.max(16, painter.height).toDouble() + 16;
    }

    final total = cards.fold<double>(
      0,
      (sum, item) => sum + measure(item.message) + 4,
    );
    if (total <= height) {
      painter.dispose();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, item) in cards.indexed) ...[
            if (index > 0) const SizedBox(height: 4),
            _noticeCard(item, style),
          ],
        ],
      );
    }

    // Keep the operational message first, then framing before posture/face.
    // Compact cues retain their original lifetimes; no new alert timer.
    const short = {
      'camera_framing_warning': 1,
      'missing_landmarks_warning': 2,
      'face_attention_warning': 3,
      'persistent_posture_warning': 4,
      'temporary_rehearsal_alert': 5,
    };
    cards.sort((a, b) => (short[a.id] ?? 0).compareTo(short[b.id] ?? 0));
    final first = cards.first;
    final cues = cards
        .map(
          (item) => switch (item.id) {
            'camera_framing_warning' =>
              item.message.contains('farther') ? 'Step back' : 'Move closer',
            'missing_landmarks_warning' => 'Move into view',
            'face_attention_warning' => 'Face camera',
            'persistent_posture_warning' => 'Sit or stand tall',
            'temporary_rehearsal_alert' => item.message.replaceFirst(
              'Filler detected: ',
              'Filler: ',
            ),
            _ => item.message,
          },
        )
        .toList();
    final full = cues.join(' · ');
    final showAll = measure(full) <= height;
    painter.dispose();
    return Semantics(
      label: cards.map((item) => item.message).join('. '),
      excludeSemantics: true,
      child: Container(
        key: Key(first.id),
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xF21A2938),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: first.color),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: width - 18,
                  child: Text(
                    showAll ? full : cues.first,
                    textAlign: TextAlign.center,
                    style: style,
                  ),
                ),
              ),
            ),
            if (!showAll && cards.length > 1)
              Wrap(
                spacing: 10,
                children: [
                  for (final item in cards.skip(1))
                    Icon(item.icon, size: 18, color: item.color),
                ],
              ),
          ],
        ),
      ),
    );
  }

  _Notice _card(
    String id,
    String message,
    IconData icon, {
    Color color = warningOrange,
  }) => (id: id, message: message, icon: icon, color: color);

  Widget _noticeCard(_Notice notice, TextStyle style) {
    final (:id, :message, :icon, :color) = notice;
    return Container(
      key: Key(id),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xE61A2938),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .55)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 6),
          Expanded(child: Text(message, style: style)),
        ],
      ),
    );
  }
}

typedef _Notice = ({String id, String message, IconData icon, Color color});
