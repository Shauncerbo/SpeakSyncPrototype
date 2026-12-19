import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/models/practice_session.dart';
import 'package:speaksync_prototype/services/topic_attempt_tracking.dart';
import 'package:speaksync_prototype/services/topic_score_trends.dart';

import 'phase_4d1_overall_scoring_test.dart' as fixture;
import 'phase_4d2_ranking_test.dart' as ranking;

TopicScoreTrends trends(List<PracticeSession> sessions) => TopicScoreTrends(
  TopicAttemptTracking.groupSessions(sessions, userId: 'uid-a').single,
);

void main() {
  test(
    'chronological overall and component trends preserve score precision',
    () {
      final first = ranking.measured('first', 85, 1);
      final last = ranking.measured('last', 95, 3);
      final result = trends([last, first]);
      expect(
        result
            .points(TopicScoreMetric.overall)
            .map((point) => point.attemptNumber),
        [1, 2],
      );
      expect(
        result.points(TopicScoreMetric.overall).map((point) => point.score),
        [85, 95],
      );
      expect(result.change(TopicScoreMetric.overall), 10);
      expect(result.change(TopicScoreMetric.pace), 0);
      expect(result.change(TopicScoreMetric.fillers), 0);
      expect(result.change(TopicScoreMetric.posture), 40);
      expect(result.change(TopicScoreMetric.camera), 0);
    },
  );

  test(
    'component availability remains separate from overall ranking eligibility',
    () {
      final partial = fixture.makeSession(
        ownerUserId: 'uid-a',
        isStoredRehearsal: true,
        goodUs: 0,
        monitorCamera: false,
      );
      final result = trends([partial]);
      expect(result.points(TopicScoreMetric.pace).single.score, 100);
      expect(result.points(TopicScoreMetric.posture).single.score, 0);
      expect(result.points(TopicScoreMetric.camera).single.score, isNull);
      expect(result.points(TopicScoreMetric.overall).single.score, isNull);
      expect(result.change(TopicScoreMetric.pace), isNull);
    },
  );

  test('unavailable endpoints are never substituted or converted to zero', () {
    final real = ranking.measured('real', 85, 2);
    final unknown = fixture.makeSession(
      id: 'unknown',
      ownerUserId: 'uid-a',
      isStoredRehearsal: true,
      dateTime: DateTime(2026, 1, 1),
      speechAudioIncomplete: null,
    );
    final prototype = fixture.makeSession(
      id: 'prototype',
      ownerUserId: 'uid-a',
      isStoredRehearsal: true,
      dateTime: DateTime(2026, 1, 3),
      prototype: true,
    );
    final result = trends([real, prototype, unknown]);
    expect(
      result.points(TopicScoreMetric.overall).map((point) => point.score),
      [null, 85, null],
    );
    expect(result.points(TopicScoreMetric.pace).map((point) => point.score), [
      null,
      100,
      null,
    ]);
    expect(result.change(TopicScoreMetric.overall), isNull);
    expect(result.change(TopicScoreMetric.pace), isNull);
    final temporary = fixture.makeSession(
      id: 'temporary',
      ownerUserId: 'uid-a',
      isStoredRehearsal: false,
    );
    for (final metric in TopicScoreMetric.values) {
      expect(trends([temporary]).points(metric).single.score, isNull);
    }
  });
}
