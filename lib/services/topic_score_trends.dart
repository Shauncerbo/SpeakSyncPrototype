import 'performance_scoring.dart';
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

/// An arithmetic explanation of a change in two already eligible overall
/// scores, not an additional performance score or a causal assessment.
class TopicPerformanceInsights {
  const TopicPerformanceInsights._(this.overallChange, this.contributions);
  static const weights = {
    TopicScoreMetric.pace: PerformanceScoring.paceWeight,
    TopicScoreMetric.fillers: PerformanceScoring.fillerWeight,
    TopicScoreMetric.posture: PerformanceScoring.postureWeight,
    TopicScoreMetric.camera: PerformanceScoring.cameraFacingWeight,
  };
  final double overallChange;
  final Map<TopicScoreMetric, double> contributions;

  List<TopicScoreMetric> get largestPositive {
    final positive = contributions.entries
        .where((entry) => entry.value > 0)
        .toList();
    if (positive.isEmpty) return const [];
    final largest = positive
        .map((entry) => entry.value)
        .reduce((a, b) => a > b ? a : b);
    return positive
        .where((entry) => (entry.value - largest).abs() <= 1e-9)
        .map((entry) => entry.key)
        .toList(growable: false);
  }

  List<TopicScoreMetric> get declined => contributions.entries
      .where((entry) => entry.value < 0)
      .map((entry) => entry.key)
      .toList(growable: false);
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
      final eligible = TopicAttemptTracking.isCompletedStudentRehearsal(
        attempt,
        group.ownerUserId,
      );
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

  TopicPerformanceInsights? get insights {
    final overallChange = change(TopicScoreMetric.overall);
    if (overallChange == null) return null;
    final contributions = <TopicScoreMetric, double>{};
    for (final entry in TopicPerformanceInsights.weights.entries) {
      final difference = change(entry.key);
      if (difference == null) return null;
      contributions[entry.key] = difference * entry.value;
    }
    final sum = contributions.values.fold(0.0, (total, value) => total + value);
    // The existing overall evaluator allows a 1e-9 stored-score tolerance
    // per endpoint. Allow that accumulated tolerance plus floating-point
    // arithmetic noise; never present inconsistent contributions.
    if ((sum - overallChange).abs() > 2.1e-9) return null;
    return TopicPerformanceInsights._(
      overallChange,
      Map.unmodifiable(contributions),
    );
  }
}
