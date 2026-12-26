import '../models/practice_session.dart';
import 'topic_attempt_tracking.dart';
import 'topic_score_trends.dart';

/// Read-only Home projection of the existing saved-topic analytics. Never
/// substitute a previous scored report when the latest report is unscored.
class HomePerformanceOverview {
  const HomePerformanceOverview._({
    required this.latest,
    required this.attemptNumber,
    required this.scores,
    required this.recentOverallPoints,
  });

  factory HomePerformanceOverview.fromHistory(
    Iterable<PracticeSession> history, {
    required String? userId,
  }) {
    final groups = TopicAttemptTracking.groupSessions(history, userId: userId);
    TopicAttemptGroup? latestGroup;
    PracticeSession? latest;
    for (final group in groups) {
      // The group is chronological, including unscored and incomplete entries.
      // Choose the latest genuine saved report, not the latest valid score.
      final completed = group.completedAttempts;
      if (completed.isEmpty) continue;
      final candidate = completed.last;
      if (latest == null ||
          candidate.dateTime.isAfter(latest.dateTime) ||
          (candidate.dateTime == latest.dateTime &&
              candidate.id.compareTo(latest.id) > 0)) {
        latest = candidate;
        latestGroup = group;
      }
    }
    if (latest == null || latestGroup == null) {
      return const HomePerformanceOverview._(
        latest: null,
        attemptNumber: null,
        scores: {},
        recentOverallPoints: [],
      );
    }

    final attemptNumber = latestGroup.attemptNumberFor(latest.id);
    final trends = TopicScoreTrends(latestGroup);
    final scores = <TopicScoreMetric, double?>{
      for (final metric in TopicScoreMetric.values)
        metric: trends.points(metric)[attemptNumber - 1].score,
    };
    // Filter before limiting the window, so unavailable attempts cannot hide
    // earlier eligible scores. Keep original attempt numbers and ordering.
    final eligible = trends
        .points(TopicScoreMetric.overall)
        .take(attemptNumber)
        .where((point) => point.score != null)
        .toList();
    final first = (eligible.length - 5).clamp(0, eligible.length);
    return HomePerformanceOverview._(
      latest: latest,
      attemptNumber: attemptNumber,
      scores: Map.unmodifiable(scores),
      recentOverallPoints: List.unmodifiable(eligible.skip(first)),
    );
  }

  final PracticeSession? latest;
  final int? attemptNumber;
  final Map<TopicScoreMetric, double?> scores;
  final List<TopicScorePoint> recentOverallPoints;

  double? scoreFor(TopicScoreMetric metric) => scores[metric];
}
