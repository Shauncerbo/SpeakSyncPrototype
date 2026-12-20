import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/practice_session.dart';
import 'common_widgets.dart';

/// Presentation-only coaching based on the final session measurements.
class CoachingTipsPanel extends StatelessWidget {
  const CoachingTipsPanel({super.key, required this.session});

  final PracticeSession session;

  @override
  Widget build(BuildContext context) {
    final pace = session.speakingPace;
    final fillers = session.fillerAnalysis;
    final scores = session.performanceScoring;
    final speechAvailable =
        !session.isDemoSession &&
        !session.isPrototypeData &&
        session.speechAudioIncomplete != true;
    final paceAvailable =
        speechAvailable && session.monitorPace && pace.wordsPerMinute != null;
    final fillerAvailable =
        speechAvailable && session.monitorFillers && fillers.perMinute != null;
    final paceClass = pace.classification;
    final fillerClass = fillers.classification;
    final posture = scores.posture;
    final facing = scores.cameraFacing;
    final postureClass = posture.category;
    final facingClass = facing.category;
    bool goodVisual(String? category) =>
        category == 'Excellent' || category == 'Good';
    final framing = session.cameraFramingMilliseconds;
    final framingValid =
        !session.isDemoSession &&
        !session.isPrototypeData &&
        session.monitorBodyLanguage &&
        framing != null &&
        framing.values.every((value) => value >= 0) &&
        framing.keys.every(
          (key) => const {'tooClose', 'proper', 'tooFar'}.contains(key),
        );
    final close = framingValid ? (framing['tooClose'] ?? 0) : 0;
    final far = framingValid ? (framing['tooFar'] ?? 0) : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CoachingCard(
          title: 'Speaking Pace',
          icon: Icons.speed_rounded,
          measurement: paceAvailable
              ? '${pace.wordsPerMinute!.toStringAsFixed(1)} WPM · $paceClass'
              : null,
          good: paceClass == 'Target / Effective',
          advice: paceClass == 'Slow'
              ? 'Practise a steadier rhythm while pausing between ideas.'
              : paceClass == 'Fast'
              ? 'Slow down slightly and pause between key ideas.'
              : 'Your pace was in the target range. Keep that steady rhythm.',
        ),
        _CoachingCard(
          title: 'Filler Words',
          icon: Icons.chat_bubble_outline_rounded,
          measurement: fillerAvailable
              ? '${fillers.total} detected · ${fillers.perMinute!.toStringAsFixed(2)} fillers/min · $fillerClass'
              : null,
          good: fillerClass == 'Very Low' || fillerClass == 'Low',
          advice: fillerClass == 'Very Low' || fillerClass == 'Low'
              ? 'Your detected filler frequency was low. Keep using intentional pauses.'
              : 'Practise a short section and replace unnecessary fillers with a calm pause.',
        ),
        _CoachingCard(
          title: 'Posture',
          icon: Icons.accessibility_new_rounded,
          measurement: !session.isPrototypeData && posture.isAvailable
              ? '${posture.score!.toStringAsFixed(2)}% acceptable · $postureClass'
              : null,
          good: goodVisual(postureClass),
          advice: goodVisual(postureClass)
              ? 'Your upper-body posture generally met the current criteria. Keep your shoulders relaxed.'
              : 'Keep your shoulders level and your upper body upright.',
        ),
        _CoachingCard(
          title: 'Camera-Facing',
          icon: Icons.face_outlined,
          measurement: !session.isPrototypeData && facing.isAvailable
              ? '${facing.score!.toStringAsFixed(2)}% facing · $facingClass'
              : null,
          good: goodVisual(facingClass),
          advice: goodVisual(facingClass)
              ? 'Your head generally faced the camera during valid analysis. Keep it up.'
              : 'Try facing the camera more consistently while speaking.',
        ),
        if (close > 0 || far > 0)
          _CoachingCard(
            title: 'Camera Framing',
            icon: Icons.crop_free_rounded,
            measurement: [
              if (close > 0) 'Too close',
              if (far > 0) 'Too far',
            ].join(' · '),
            good: false,
            advice: close > 0 && far > 0
                ? 'Check your position in the preview before rehearsing.'
                : close > 0
                ? 'Move farther from the camera and check the preview.'
                : 'Move closer to the camera and check the preview.',
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text(
            'About these tips',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          children: const [
            Text(
              'Speech recognition can miss words, and detected filler expressions may be meaningful in context. Visual results use valid analysis time only; camera-facing estimates head direction, not eye contact. Measurement accuracy still requires device testing.',
            ),
          ],
        ),
      ],
    );
  }
}

class _CoachingCard extends StatelessWidget {
  const _CoachingCard({
    required this.title,
    required this.icon,
    required this.measurement,
    required this.good,
    required this.advice,
  });
  final String title;
  final IconData icon;
  final String? measurement;
  final bool good;
  final String advice;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: InfoBanner(
      icon: icon,
      title: title,
      color: measurement == null
          ? const Color(0xFF617085)
          : good
          ? successGreen
          : warningOrange,
      message: measurement == null
          ? 'Measurement unavailable for this rehearsal.'
          : '$measurement\n$advice',
    ),
  );
}
