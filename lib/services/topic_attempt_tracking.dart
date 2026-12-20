import '../models/practice_session.dart';
import '../storage/hive_box_names.dart';
import 'speaking_pace.dart';
import 'performance_scoring.dart';

enum TopicMetricTrend { improved, declined, unchanged }

/// Full-precision values extracted from already eligible rehearsal reports.
/// Constructing a comparison key alone does not grant ranking eligibility.
class TopicRankingEvidence {
  const TopicRankingEvidence({
    required this.overallScore,
    required this.fillersPerMinute,
    required this.wordsPerMinute,
    required this.posturePercentage,
    required this.date,
    required this.sessionId,
  });

  final double overallScore;
  final double fillersPerMinute;
  final double wordsPerMinute;
  final double posturePercentage;
  final DateTime date;
  final String sessionId;
}

enum _RankingCriterion { overall, fillers, pace, posture, timestamp, sessionId }

typedef _RankedAttempt = ({
  PracticeSession session,
  TopicRankingEvidence evidence,
});

class TopicMetricComparison {
  const TopicMetricComparison({
    required this.label,
    required this.firstValue,
    required this.latestValue,
    required this.summary,
    required this.trend,
  });

  final String label;
  final String firstValue;
  final String latestValue;
  final String summary;
  final TopicMetricTrend trend;
}

class TopicAttemptGroup {
  TopicAttemptGroup._({
    required this.key,
    required this.topic,
    required this.speechType,
    required this.ownerUserId,
    required List<PracticeSession> attempts,
  }) : attempts = List.unmodifiable(attempts);

  final String key;
  final String topic;
  final String speechType;
  final String ownerUserId;

  /// Oldest to newest. Attempt numbers always use this order and never change
  /// when future performance ranking becomes available.
  final List<PracticeSession> attempts;

  PracticeSession get firstAttempt => attempts.first;
  PracticeSession get latestAttempt => attempts.last;

  /// Genuine, completed, locally saved attempts. History still includes
  /// incomplete and older unverified records with their original numbers.
  late final List<PracticeSession> completedAttempts = List.unmodifiable(
    attempts.where(
      (attempt) => TopicAttemptTracking.isCompletedStudentRehearsal(
        attempt,
        ownerUserId,
      ),
    ),
  );

  bool get hasComparableSavedEndpoints =>
      attempts.length >= 2 &&
      TopicAttemptTracking.isCompletedStudentRehearsal(
        firstAttempt,
        ownerUserId,
      ) &&
      TopicAttemptTracking.isCompletedStudentRehearsal(
        latestAttempt,
        ownerUserId,
      );

  /// Do not substitute a different first/latest endpoint when one is missing.
  /// Unknown capture completeness cannot establish comparable speech data.
  List<TopicMetricComparison> get savedDeliveryComparisons {
    if (!hasComparableSavedEndpoints) return const [];
    return _deliveryComparisons(requireCompleteSpeech: true);
  }

  int attemptNumberFor(String sessionId) {
    final index = attempts.indexWhere((attempt) => attempt.id == sessionId);
    return index < 0 ? 0 : index + 1;
  }

  /// Provisional individual rankings use the full-precision, revalidated score.
  late final List<_RankedAttempt> _rankedEntries = _buildRanking();
  late final List<PracticeSession> rankedAttempts = List.unmodifiable(
    _rankedEntries.map((entry) => entry.session),
  );

  List<_RankedAttempt> _buildRanking() {
    final ranked = <_RankedAttempt>[];
    for (final attempt in attempts) {
      if (!TopicAttemptTracking.isCompletedStudentRehearsal(
            attempt,
            ownerUserId,
          ) ||
          !const {
            'prepared',
            'persuasive',
            'impromptu',
          }.contains(attempt.speechType.trim().toLowerCase())) {
        continue;
      }
      final score = attempt.rankableOverallScore;
      if (score == null) continue;
      // The existing complete-case evaluator already requires a verified
      // positive WPM, nonnegative filler frequency, and precise visual times.
      // Use that same evidence without relying on rounded display percentages.
      final wpm = _measuredWpm(attempt);
      final fillers = _measuredFillersPerMinute(attempt);
      final posture = PerformanceScoring.preciseVisualScore(
        numeratorMicroseconds: attempt.postureAcceptableMicroseconds,
        denominatorMicroseconds: attempt.postureValidMicroseconds,
        duration: attempt.duration,
        minimumValidDuration: const Duration(
          seconds: PerformanceScoringPolicy.overallMinimumPostureSeconds,
        ),
      );
      // Defensive check of evidence already implied by eligibility. Never
      // substitute zero for missing measurements or use legacy rounded scores.
      if (!score.isFinite ||
          wpm == null ||
          !wpm.isFinite ||
          wpm <= 0 ||
          fillers == null ||
          !fillers.isFinite ||
          fillers < 0 ||
          posture == null ||
          !posture.isFinite ||
          posture < 0 ||
          posture > 100) {
        continue;
      }
      ranked.add((
        session: attempt,
        evidence: TopicRankingEvidence(
          overallScore: score,
          fillersPerMinute: fillers,
          wordsPerMinute: wpm,
          posturePercentage: posture,
          date: attempt.dateTime,
          sessionId: attempt.id,
        ),
      ));
    }
    ranked.sort(
      (a, b) => TopicAttemptTracking.compareRanking(a.evidence, b.evidence),
    );
    return List.unmodifiable(ranked);
  }

  bool get rankingAvailable => rankedAttempts.length >= 2;
  PracticeSession? get bestAttempt =>
      rankingAvailable ? rankedAttempts.first : null;

  /// Explain a tied or display-rounded top score without implying a larger
  /// numerical result or treating administrative ordering as better speech.
  String? get bestAttemptTieNote {
    if (!rankingAvailable) return null;
    final best = _rankedEntries[0].evidence;
    final next = _rankedEntries[1].evidence;
    if (best.overallScore != next.overallScore) {
      return best.overallScore.toStringAsFixed(2) ==
              next.overallScore.toStringAsFixed(2)
          ? 'Displayed scores match after rounding; the higher unrounded overall score ranks first.'
          : null;
    }
    return switch (TopicAttemptTracking._rankingDecision(
      best,
      next,
    ).criterion) {
      _RankingCriterion.fillers =>
        'Overall scores are tied. Lower filler frequency breaks the tie.',
      _RankingCriterion.pace =>
        'Overall scores are tied. Speaking pace closer to the target range breaks the tie.',
      _RankingCriterion.posture =>
        'Overall scores are tied. Higher acceptable-posture percentage breaks the tie.',
      _RankingCriterion.timestamp =>
        'Performance criteria are tied. The newer rehearsal is listed first for administrative ordering, not better measured performance.',
      _RankingCriterion.sessionId =>
        'Performance criteria and timestamp are tied. Session ID determines the order only, not better measured performance.',
      _RankingCriterion.overall => null,
    };
  }

  int? performanceRankFor(String sessionId) {
    if (!rankingAvailable) return null;
    final index = rankedAttempts.indexWhere(
      (attempt) => attempt.id == sessionId,
    );
    return index < 0 ? null : index + 1;
  }

  List<TopicMetricComparison> get improvementComparisons =>
      _deliveryComparisons();

  List<TopicMetricComparison> _deliveryComparisons({
    bool requireCompleteSpeech = false,
  }) {
    if (attempts.length < 2) return const [];
    final first = firstAttempt;
    final latest = latestAttempt;
    final comparisons = <TopicMetricComparison>[];

    final speechComparable =
        !requireCompleteSpeech ||
        (first.speechAudioIncomplete == false &&
            latest.speechAudioIncomplete == false);
    final firstWpm = speechComparable ? _measuredWpm(first) : null;
    final latestWpm = speechComparable ? _measuredWpm(latest) : null;
    if (firstWpm != null && latestWpm != null) {
      final firstDistance = TopicAttemptTracking.paceDistanceFromTarget(
        firstWpm,
      );
      final latestDistance = TopicAttemptTracking.paceDistanceFromTarget(
        latestWpm,
      );
      final distanceChange = firstDistance - latestDistance;
      final trend = _trendFromChange(distanceChange);
      final summary = switch (trend) {
        TopicMetricTrend.improved =>
          'Moved ${_number(distanceChange)} WPM closer to the ${SpeakingPace.targetRangeLabel} target.',
        TopicMetricTrend.declined =>
          'Moved ${_number(distanceChange.abs())} WPM farther from the ${SpeakingPace.targetRangeLabel} target.',
        TopicMetricTrend.unchanged
            when firstDistance == 0 && latestDistance == 0 =>
          'Both attempts are within the ${SpeakingPace.targetRangeLabel} target.',
        TopicMetricTrend.unchanged =>
          'Distance from the ${SpeakingPace.targetRangeLabel} target stayed the same.',
      };
      comparisons.add(
        TopicMetricComparison(
          label: 'Speaking pace',
          firstValue: '${_number(firstWpm)} WPM',
          latestValue: '${_number(latestWpm)} WPM',
          summary: summary,
          trend: trend,
        ),
      );
    }

    final firstFillers = speechComparable
        ? _measuredFillersPerMinute(first)
        : null;
    final latestFillers = speechComparable
        ? _measuredFillersPerMinute(latest)
        : null;
    if (firstFillers != null && latestFillers != null) {
      final improvement = firstFillers - latestFillers;
      final trend = _trendFromChange(improvement);
      comparisons.add(
        TopicMetricComparison(
          label: 'Filler frequency',
          firstValue: '${_number(firstFillers)} per min',
          latestValue: '${_number(latestFillers)} per min',
          summary: switch (trend) {
            TopicMetricTrend.improved =>
              '${_number(improvement)} fewer detected fillers per minute.',
            TopicMetricTrend.declined =>
              '${_number(improvement.abs())} more detected fillers per minute.',
            TopicMetricTrend.unchanged =>
              'Detected fillers per minute stayed the same.',
          },
          trend: trend,
        ),
      );
    }

    final firstPosture = first.measuredPosturePercentage;
    final latestPosture = latest.measuredPosturePercentage;
    if (firstPosture != null && latestPosture != null) {
      comparisons.add(
        _percentageComparison(
          label: 'Acceptable posture time',
          first: firstPosture,
          latest: latestPosture,
        ),
      );
    }

    final firstFacing = first.measuredAttentionPercentage;
    final latestFacing = latest.measuredAttentionPercentage;
    if (firstFacing != null && latestFacing != null) {
      comparisons.add(
        _percentageComparison(
          label: 'Estimated camera-facing time',
          first: firstFacing,
          latest: latestFacing,
        ),
      );
    }

    return List.unmodifiable(comparisons);
  }

  static TopicMetricComparison _percentageComparison({
    required String label,
    required int first,
    required int latest,
  }) {
    final change = latest - first;
    final trend = change > 0
        ? TopicMetricTrend.improved
        : change < 0
        ? TopicMetricTrend.declined
        : TopicMetricTrend.unchanged;
    return TopicMetricComparison(
      label: label,
      firstValue: '$first%',
      latestValue: '$latest%',
      summary: switch (trend) {
        TopicMetricTrend.improved => 'Increased by $change percentage points.',
        TopicMetricTrend.declined =>
          'Decreased by ${change.abs()} percentage points.',
        TopicMetricTrend.unchanged =>
          'The measured percentage stayed the same.',
      },
      trend: trend,
    );
  }

  static double? _measuredWpm(PracticeSession session) {
    if (session.isDemoSession ||
        session.speechAudioIncomplete == true ||
        !session.monitorPace ||
        session.textTranscript?.trim().isEmpty != false ||
        session.duration.inMicroseconds <= 0) {
      return null;
    }
    return session.speakingPace.wordsPerMinute;
  }

  static double? _measuredFillersPerMinute(PracticeSession session) {
    if (session.isDemoSession ||
        session.speechAudioIncomplete == true ||
        !session.monitorFillers ||
        session.textTranscript?.trim().isEmpty != false ||
        session.duration.inMicroseconds <= 0) {
      return null;
    }
    return session.fillerAnalysis.perMinute;
  }

  static TopicMetricTrend _trendFromChange(double change) {
    if (change > .05) return TopicMetricTrend.improved;
    if (change < -.05) return TopicMetricTrend.declined;
    return TopicMetricTrend.unchanged;
  }

  static String _number(double value) {
    final rounded = value.roundToDouble();
    return value == rounded
        ? rounded.toInt().toString()
        : value.toStringAsFixed(1);
  }
}

class TopicAttemptTracking {
  const TopicAttemptTracking._();

  static bool isCompletedStudentRehearsal(
    PracticeSession session,
    String? userId,
  ) =>
      userId != null &&
      userId.isNotEmpty &&
      userId != AppUserIds.demo &&
      session.ownerUserId == userId &&
      session.id.trim().isNotEmpty &&
      session.isStoredRehearsal &&
      !session.isDemoSession &&
      !session.isPrototypeData &&
      !session.isIncompleteRehearsal;

  static List<TopicAttemptGroup> groupSessions(
    Iterable<PracticeSession> sessions, {
    required String? userId,
  }) {
    if (userId == null || userId.trim().isEmpty || userId != userId.trim()) {
      return const [];
    }
    final grouped = <String, List<PracticeSession>>{};
    final seenSessionIds = <String>{};
    for (final session in sessions) {
      if (session.ownerUserId != userId) continue;
      // A duplicate input record must not fabricate a second eligible attempt.
      if (!seenSessionIds.add(session.id)) continue;
      final key = topicKey(session.title, session.speechType);
      grouped.putIfAbsent(key, () => []).add(session);
    }

    final groups = grouped.entries.map((entry) {
      final attempts = entry.value
        ..sort((a, b) {
          final dateOrder = a.dateTime.compareTo(b.dateTime);
          return dateOrder != 0 ? dateOrder : a.id.compareTo(b.id);
        });
      final latest = attempts.last;
      return TopicAttemptGroup._(
        key: entry.key,
        topic: latest.title.trim(),
        speechType: latest.speechType,
        ownerUserId: userId,
        attempts: attempts,
      );
    }).toList();
    groups.sort(
      (a, b) => b.latestAttempt.dateTime.compareTo(a.latestAttempt.dateTime),
    );
    return List.unmodifiable(groups);
  }

  static TopicAttemptGroup? groupForSession(
    Iterable<PracticeSession> sessions,
    PracticeSession session, {
    required String? userId,
  }) {
    if (userId == null || session.ownerUserId != userId) return null;
    final key = topicKey(session.title, session.speechType);
    for (final group in groupSessions(sessions, userId: userId)) {
      if (group.key == key) return group;
    }
    return null;
  }

  /// Phase 6B: apply performance-based criteria before administrative fallbacks.
  /// No display rounding or epsilon is used to establish a tie.
  static int compareRanking(TopicRankingEvidence a, TopicRankingEvidence b) =>
      _rankingDecision(a, b).order;

  static int _ascending(double a, double b) => a == b ? 0 : a.compareTo(b);

  static ({int order, _RankingCriterion criterion}) _rankingDecision(
    TopicRankingEvidence a,
    TopicRankingEvidence b,
  ) {
    final overall = _ascending(b.overallScore, a.overallScore);
    if (overall != 0) {
      return (order: overall, criterion: _RankingCriterion.overall);
    }
    final fillers = _ascending(a.fillersPerMinute, b.fillersPerMinute);
    if (fillers != 0) {
      return (order: fillers, criterion: _RankingCriterion.fillers);
    }
    final pace = _ascending(
      paceDistanceFromTarget(a.wordsPerMinute),
      paceDistanceFromTarget(b.wordsPerMinute),
    );
    if (pace != 0) return (order: pace, criterion: _RankingCriterion.pace);
    final posture = _ascending(b.posturePercentage, a.posturePercentage);
    if (posture != 0) {
      return (order: posture, criterion: _RankingCriterion.posture);
    }
    final date = b.date.compareTo(a.date);
    if (date != 0) return (order: date, criterion: _RankingCriterion.timestamp);
    return (
      order: a.sessionId.compareTo(b.sessionId),
      criterion: _RankingCriterion.sessionId,
    );
  }

  static double paceDistanceFromTarget(double wpm) {
    if (wpm < SpeakingPace.targetMinimumWpm) {
      return SpeakingPace.targetMinimumWpm - wpm;
    }
    if (wpm > SpeakingPace.targetMaximumWpm) {
      return wpm - SpeakingPace.targetMaximumWpm;
    }
    return 0;
  }

  static const rankingTiePolicy =
      'Scores display two decimals; equal displayed scores can differ internally. Exact overall ties use lower filler frequency, pace closer to target, then higher acceptable posture. Timestamp and session ID only determine administrative order when performance criteria are tied.';

  /// Existing Hive records already contain title and speech type. A normalized
  /// key therefore supports legacy data without a destructive schema change.
  static String topicKey(String topic, String speechType) {
    final normalizedTopic = topic
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'''[.,!?;:'"“”‘’()\[\]{}\-_\\/]+'''), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '${speechType.trim().toLowerCase()}::${normalizedTopic.isEmpty ? 'untitled' : normalizedTopic}';
  }
}
