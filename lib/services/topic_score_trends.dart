import '../models/practice_session.dart';
import '../storage/hive_box_names.dart';
import 'topic_attempt_tracking.dart';

enum TopicScoreMetric {
  overall('Overall', 'Overall Performance Score'),
  pace('Pace', 'Speaking Pace Score'),
  fillers('Filler', 'Filler-Word Score'),
  posture('Posture', 'Posture Score'),
  camera('Camera', 'Camera-Facing Score');

  const TopicScoreMetric(this.shortLabel, this.label);
  final String shortLabel;
  final String label;
}

class TopicScorePoint {
  const TopicScorePoint({
    required this.attemptNumber,
    required this.date,
    required this.score,
  });
  final int attemptNumber;
  final DateTime date;
  final double? score;
}

/// Read-only analytics projection. No new score formula, policy or rank is
/// calculated here. Null points preserve chronological gaps in history.
class TopicScoreTrends {
  TopicScoreTrends(TopicAttemptGroup group) {
    final rankable = group.rankedAttempts.map((attempt) => attempt.id).toSet();
    final series = {
      for (final metric in TopicScoreMetric.values) metric: <TopicScorePoint>[],
    };
    for (final (index, attempt) in group.attempts.indexed) {
      final eligible = _eligible(attempt, group.ownerUserId);
      final summary = eligible ? attempt.performanceScoring : null;
      // Unknown/partial speech capture cannot establish comparable speech
      // scores, even if the historical report retains a provisional value.
      final speechComplete = attempt.speechAudioIncomplete == false;
      final values = <TopicScoreMetric, double?>{
        TopicScoreMetric.overall: eligible && rankable.contains(attempt.id)
            ? summary?.overall.score
            : null,
        TopicScoreMetric.pace: speechComplete ? summary?.pace.score : null,
        TopicScoreMetric.fillers: speechComplete
            ? summary?.fillers.score
            : null,
        TopicScoreMetric.posture: summary?.posture.score,
        TopicScoreMetric.camera: summary?.cameraFacing.score,
      };
      for (final metric in TopicScoreMetric.values) {
        series[metric]!.add(
          TopicScorePoint(
            attemptNumber: index + 1,
            date: attempt.dateTime,
            score: values[metric],
          ),
        );
      }
    }
    _points = Map.unmodifiable(
      series.map(
        (key, points) =>
            MapEntry(key, List<TopicScorePoint>.unmodifiable(points)),
      ),
    );
  }

  late final Map<TopicScoreMetric, List<TopicScorePoint>> _points;

  static bool _eligible(PracticeSession attempt, String owner) =>
      owner != AppUserIds.demo &&
      attempt.ownerUserId == owner &&
      attempt.isStoredRehearsal &&
      !attempt.isIncompleteRehearsal &&
      !attempt.isDemoSession &&
      !attempt.isPrototypeData;

  List<TopicScorePoint> points(TopicScoreMetric metric) => _points[metric]!;

  /// Compare the actual first and latest attempts, never substitute a different
  /// endpoint when its score is unavailable.
  double? change(TopicScoreMetric metric) {
    final values = points(metric);
    if (values.length < 2 ||
        values.first.score == null ||
        values.last.score == null) {
      return null;
    }
    return values.last.score! - values.first.score!;
  }
}
