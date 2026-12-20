import '../models/practice_session.dart';
import 'topic_attempt_tracking.dart';

/// Descriptive activity only. No score or ranking is needed for a completed
/// saved rehearsal to contribute to these counts.
class RehearsalActivity {
  RehearsalActivity(
    Iterable<PracticeSession> sessions, {
    required String? userId,
    required DateTime now,
  }) {
    final seen = <String>{};
    final completed = sessions
        .where(
          (session) =>
              TopicAttemptTracking.isCompletedStudentRehearsal(
                session,
                userId,
              ) &&
              seen.add(session.id),
        )
        .toList();
    completedCount = completed.length;
    final durations = completed
        .map((session) => session.duration)
        .where((duration) => duration > Duration.zero)
        .toList();
    durationCount = durations.length;
    totalDuration = durations.fold(
      Duration.zero,
      (sum, duration) => sum + duration,
    );
    averageDuration = durations.isEmpty
        ? null
        : Duration(
            microseconds: (totalDuration.inMicroseconds / durations.length)
                .round(),
          );
    final weekStart = now.subtract(const Duration(days: 7));
    lastSevenDays = completed
        .where(
          (session) =>
              !session.dateTime.isBefore(weekStart) &&
              !session.dateTime.isAfter(now),
        )
        .length;
    final counts = {for (final type in speechTypes) type: 0};
    for (final session in completed) {
      final type = session.speechType.trim().toLowerCase();
      for (final supported in speechTypes) {
        if (type == supported.toLowerCase()) {
          counts[supported] = counts[supported]! + 1;
        }
      }
    }
    countsBySpeechType = Map.unmodifiable(counts);
    otherCount =
        completedCount - counts.values.fold(0, (sum, count) => sum + count);
  }

  static const speechTypes = ['Prepared', 'Persuasive', 'Impromptu'];
  late final int completedCount;
  late final Duration totalDuration;
  late final int durationCount;
  late final Duration? averageDuration;
  late final int lastSevenDays;
  late final Map<String, int> countsBySpeechType;
  late final int otherCount;
}
