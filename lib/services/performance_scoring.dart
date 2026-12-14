import 'filler_analysis.dart';
import 'speaking_pace.dart';

/// The scoring framework is operational, but its researcher-designed rules are
/// provisional and are not academically validated.
///
/// P1 proportional pace scoring is researcher-approved for prototype use.
/// The P1 and bounded-linear filler rules are researcher-designed prototypes.
class PerformanceScoringPolicy {
  static const currentId = 'phase4b3.p1-proportional-v2';
  static const fillerId = 'phase4c.filler-bounded-linear-v1';
  static const overallId = 'phase4d1.overall-weighted-v1';
  static const overallMinimumPostureSeconds = 3;
  static const overallMinimumFaceMilliseconds = 3000;
  const PerformanceScoringPolicy({
    this.id = currentId,
    this.minimumValidPostureSeconds = 3,
    this.minimumValidFaceMilliseconds = 3000,
  });

  final String id;

  /// Existing operational data-availability floors. These are not claims that
  /// three seconds is sufficient evidence for academic grading.
  final int minimumValidPostureSeconds;
  final int minimumValidFaceMilliseconds;
}

class ProvisionalComponentScore {
  const ProvisionalComponentScore({
    required this.label,
    required this.score,
    required this.measurement,
    required this.calculation,
    this.unavailableReason,
    this.category,
  });

  final String label;
  final double? score;
  final String measurement;
  final String calculation;
  final String? unavailableReason;
  final String? category;

  bool get isAvailable => score != null;
}

class PerformanceScoringSummary {
  const PerformanceScoringSummary({
    required this.policyId,
    required this.pace,
    required this.fillers,
    required this.posture,
    required this.cameraFacing,
    required this.overall,
    required this.candidateOverall,
  });

  final String policyId;
  final ProvisionalComponentScore pace;
  final ProvisionalComponentScore fillers;
  final ProvisionalComponentScore posture;
  final ProvisionalComponentScore cameraFacing;
  final ProvisionalComponentScore overall;

  /// Internal calculation for a new report; it is not a saved/displayed score.
  final double? candidateOverall;

  List<ProvisionalComponentScore> get components => [
    pace,
    fillers,
    posture,
    cameraFacing,
  ];
}

class PerformanceScoring {
  const PerformanceScoring._();

  static const double paceWeight = .25;
  static const double fillerWeight = .30;
  static const double postureWeight = .25;
  static const double cameraFacingWeight = .20;

  static PerformanceScoringSummary evaluate({
    required SpeakingPace pace,
    required FillerAnalysis fillers,
    required Duration sessionDuration,
    required bool monitorPace,
    required bool monitorFillers,
    required bool monitorPosture,
    required bool monitorCameraFacing,
    required bool isDemo,
    bool isPrototype = false,
    bool speechAudioIncomplete = false,
    double? proportionalPaceScore,
    String? paceScoringPolicyId,
    double? numericalFillerScore,
    String? fillerScoringPolicyId,
    Map<String, int>? storedFillerCounts,
    double? numericalOverallScore,
    String? overallScoringPolicyId,
    int? postureAcceptableMicroseconds,
    int? postureValidMicroseconds,
    int? cameraFacingMicroseconds,
    int? cameraValidMicroseconds,
    int? posturePercentage,
    int? goodPostureSeconds,
    int? validPostureSeconds,
    int? cameraFacingPercentage,
    int? cameraFacingSeconds,
    int? validFaceMilliseconds,
    PerformanceScoringPolicy policy = const PerformanceScoringPolicy(),
  }) {
    final paceResult = _pace(
      pace: pace,
      duration: sessionDuration,
      enabled: monitorPace,
      isDemo: isDemo,
      storedScore: proportionalPaceScore,
      storedPolicyId: paceScoringPolicyId,
      speechAudioIncomplete: speechAudioIncomplete,
    );
    final fillerResult = _fillers(
      fillers: fillers,
      duration: sessionDuration,
      enabled: monitorFillers,
      isDemo: isDemo,
      storedScore: numericalFillerScore,
      storedPolicyId: fillerScoringPolicyId,
      storedCounts: storedFillerCounts,
      speechAudioIncomplete: speechAudioIncomplete,
    );
    final postureResult = _posture(
      percentage: posturePercentage,
      acceptableSeconds: goodPostureSeconds,
      validSeconds: validPostureSeconds,
      acceptableMicroseconds: postureAcceptableMicroseconds,
      validMicroseconds: postureValidMicroseconds,
      duration: sessionDuration,
      enabled: monitorPosture,
      isDemo: isDemo,
      policy: policy,
    );
    final cameraResult = _cameraFacing(
      percentage: cameraFacingPercentage,
      facingSeconds: cameraFacingSeconds,
      validMilliseconds: validFaceMilliseconds,
      facingMicroseconds: cameraFacingMicroseconds,
      validMicroseconds: cameraValidMicroseconds,
      duration: sessionDuration,
      enabled: monitorCameraFacing,
      isDemo: isDemo,
      policy: policy,
    );
    final hasPreciseVisualEvidence =
        postureAcceptableMicroseconds != null &&
        postureValidMicroseconds != null &&
        cameraFacingMicroseconds != null &&
        cameraValidMicroseconds != null;
    final compatiblePolicy =
        policy.id == PerformanceScoringPolicy.currentId &&
        policy.minimumValidPostureSeconds ==
            PerformanceScoringPolicy.overallMinimumPostureSeconds &&
        policy.minimumValidFaceMilliseconds ==
            PerformanceScoringPolicy.overallMinimumFaceMilliseconds;
    final candidate =
        !isPrototype && !isDemo && compatiblePolicy && hasPreciseVisualEvidence
        ? weightedOverall(
            pace: paceResult.score,
            fillers: fillerResult.score,
            posture: postureResult.score,
            cameraFacing: cameraResult.score,
          )
        : null;
    final validStored =
        candidate != null &&
        numericalOverallScore != null &&
        overallScoringPolicyId == PerformanceScoringPolicy.overallId &&
        _validScore(numericalOverallScore) &&
        (candidate - numericalOverallScore).abs() <= 1e-9;
    final overall = ProvisionalComponentScore(
      label: 'Overall Performance Score',
      score: validStored ? numericalOverallScore : null,
      measurement: validStored
          ? 'Complete, provisional four-component result'
          : 'Four-component result unavailable',
      calculation:
          '(Pace × 25%) + (Filler × 30%) + (Posture × 25%) + (Camera-Facing × 20%)',
      unavailableReason: validStored
          ? null
          : 'A saved compatible overall score and all four valid components, including precise visual coverage, are required. Missing scores are never treated as zero or reweighted.',
    );
    return PerformanceScoringSummary(
      policyId: policy.id,
      pace: paceResult,
      fillers: fillerResult,
      posture: postureResult,
      cameraFacing: cameraResult,
      overall: overall,
      candidateOverall: candidate,
    );
  }

  static ProvisionalComponentScore _pace({
    required SpeakingPace pace,
    required Duration duration,
    required bool enabled,
    required bool isDemo,
    required double? storedScore,
    required String? storedPolicyId,
    required bool speechAudioIncomplete,
  }) {
    const calculation =
        'P1: below 140 WPM = 100 × (WPM ÷ 140); 140–170 WPM = 100; above 170 WPM = 100 × (170 ÷ WPM). Uses final transcript WPM.';
    if (speechAudioIncomplete) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'Speech recording was interrupted; the transcript may be incomplete.',
      );
    }
    if (isDemo) {
      return _unavailable('Speaking Pace Score', calculation, 'Demo record');
    }
    if (!enabled) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'Pace monitoring was disabled.',
      );
    }
    if (duration.inMicroseconds <= 0) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'The rehearsal duration is not positive.',
      );
    }
    final wpm = pace.wordsPerMinute;
    if (wpm == null || !wpm.isFinite || wpm <= 0) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'A recognized final transcript is required.',
      );
    }
    final measurement = '${_oneDecimal(wpm)} WPM (${pace.classification})';
    final expected = proportionalPaceScore(wpm);
    if (expected == null) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'The final WPM cannot produce a valid P1 score.',
        measurement: measurement,
      );
    }
    if (storedScore == null) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'No approved P1 score was stored for this rehearsal. Legacy records are not recalculated automatically.',
        measurement: measurement,
      );
    }
    if (storedPolicyId != PerformanceScoringPolicy.currentId) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'This historical score uses an unknown or earlier policy; it is not recalculated under the current policy.',
        measurement: measurement,
      );
    }
    if (!_validScore(storedScore) || (storedScore - expected).abs() > 1e-9) {
      return _unavailable(
        'Speaking Pace Score',
        calculation,
        'The stored P1 score is invalid or inconsistent with the final WPM.',
        measurement: measurement,
      );
    }
    return _formulaResult(
      label: 'Speaking Pace Score',
      measurement: measurement,
      calculation: calculation,
      value: storedScore,
    );
  }

  /// Researcher-approved P1 prototype formula. The returned value is not
  /// rounded; presentation code decides how many decimals to show.
  static double? proportionalPaceScore(double? wordsPerMinute) {
    final wpm = wordsPerMinute;
    if (wpm == null || !wpm.isFinite || wpm <= 0) return null;
    final score = wpm < SpeakingPace.targetMinimumWpm
        ? 100 * (wpm / SpeakingPace.targetMinimumWpm)
        : wpm <= SpeakingPace.targetMaximumWpm
        ? 100.0
        : 100 * (SpeakingPace.targetMaximumWpm / wpm);
    return score.clamp(0.0, 100.0).toDouble();
  }

  /// Equation 5: researcher-defined, provisional, and never rounded here.
  static double? boundedFillerScore(double? fillersPerMinute) {
    if (fillersPerMinute == null ||
        !fillersPerMinute.isFinite ||
        fillersPerMinute < 0) {
      return null;
    }
    return (100.0 - 5.0 * fillersPerMinute).clamp(0.0, 100.0).toDouble();
  }

  /// Only complete final-transcript measurements can produce a new score.
  static double? finalFillerScore(
    FillerAnalysis fillers,
    Duration duration, {
    required bool enabled,
  }) {
    if (!enabled ||
        duration.inMicroseconds <= 0 ||
        fillers.duration != duration ||
        !fillers.hasTranscript ||
        fillers.total < 0) {
      return null;
    }
    return boundedFillerScore(fillers.perMinute);
  }

  static bool fillerCountsMatch(
    Map<String, int> actual,
    Map<String, int> saved,
  ) =>
      actual.length == saved.length &&
      actual.entries.every((e) => saved[e.key] == e.value);

  static ProvisionalComponentScore _fillers({
    required FillerAnalysis fillers,
    required Duration duration,
    required bool enabled,
    required bool isDemo,
    required double? storedScore,
    required String? storedPolicyId,
    required Map<String, int>? storedCounts,
    required bool speechAudioIncomplete,
  }) {
    const calculation =
        'Filler Score = max(0, 100 − 5 × fillers per minute), using the final transcript and actual rehearsal duration. Researcher-defined and provisional.';
    if (speechAudioIncomplete) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'Speech recording was interrupted; the transcript may be incomplete.',
      );
    }
    if (isDemo) {
      return _unavailable('Filler-Word Score', calculation, 'Demo record');
    }
    if (!enabled) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'Filler monitoring was disabled.',
      );
    }
    if (!fillers.hasTranscript) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'A recognized final transcript is required.',
      );
    }
    if (duration.inMicroseconds <= 0 || fillers.duration != duration) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'The rehearsal duration is not positive.',
      );
    }
    final rate = fillers.perMinute;
    if (rate == null || !rate.isFinite || rate < 0) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'Filler frequency could not be calculated.',
      );
    }
    final measurement =
        '${fillers.total} detected; ${_oneDecimal(rate)} per minute (${fillers.classification})';
    if (storedCounts == null ||
        !fillerCountsMatch(fillers.counts, storedCounts)) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'Saved filler counts are missing or inconsistent with the final transcript.',
        measurement: measurement,
      );
    }
    if (storedScore == null ||
        storedPolicyId != PerformanceScoringPolicy.fillerId) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'No score under the current filler policy was saved; historical scores are not recalculated.',
        measurement: measurement,
      );
    }
    final expected = finalFillerScore(fillers, duration, enabled: enabled);
    if (!_validScore(storedScore) ||
        expected == null ||
        (storedScore - expected).abs() > 1e-9) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'The saved score is invalid or inconsistent with the final transcript.',
        measurement: measurement,
      );
    }
    return _formulaResult(
      label: 'Filler-Word Score',
      measurement: measurement,
      calculation: calculation,
      value: storedScore,
    );
  }

  static ProvisionalComponentScore _posture({
    required int? percentage,
    required int? acceptableSeconds,
    required int? validSeconds,
    required int? acceptableMicroseconds,
    required int? validMicroseconds,
    required Duration duration,
    required bool enabled,
    required bool isDemo,
    required PerformanceScoringPolicy policy,
  }) {
    const calculation =
        '100 × acceptable posture time ÷ valid pose-analysis time. Missing landmarks are excluded, not scored as poor posture.';
    if (isDemo) {
      return _unavailable('Posture Score', calculation, 'Demo record');
    }
    if (!enabled) {
      return _unavailable(
        'Posture Score',
        calculation,
        'Posture monitoring was disabled.',
      );
    }
    if (duration.inMicroseconds <= 0) {
      return _unavailable(
        'Posture Score',
        calculation,
        'The rehearsal duration is not positive.',
      );
    }
    if (percentage == null ||
        acceptableSeconds == null ||
        validSeconds == null ||
        validSeconds < policy.minimumValidPostureSeconds) {
      return _unavailable(
        'Posture Score',
        calculation,
        'At least ${policy.minimumValidPostureSeconds} seconds of valid pose analysis and its measured durations are required. This is an operational availability floor, not a validated grading-coverage rule.',
      );
    }
    if (!_validScore(percentage.toDouble()) ||
        acceptableSeconds < 0 ||
        acceptableSeconds > validSeconds ||
        validSeconds * Duration.millisecondsPerSecond >
            duration.inMilliseconds) {
      return _unavailable(
        'Posture Score',
        calculation,
        'The stored posture measurement is inconsistent.',
      );
    }
    final derived = acceptableSeconds / validSeconds * 100;
    // Acceptable/valid durations are persisted as whole seconds, so short
    // valid windows need a proportional tolerance when reproducing the ratio.
    final roundingTolerance = 100 / validSeconds + 1;
    if ((derived - percentage).abs() > roundingTolerance) {
      return _unavailable(
        'Posture Score',
        calculation,
        'The stored posture percentage does not match its measured durations.',
      );
    }
    double score = percentage.toDouble();
    if (acceptableMicroseconds != null || validMicroseconds != null) {
      final precise = preciseVisualScore(
        numeratorMicroseconds: acceptableMicroseconds,
        denominatorMicroseconds: validMicroseconds,
        duration: duration,
        minimumValidDuration: Duration(
          seconds: policy.minimumValidPostureSeconds,
        ),
      );
      if (precise == null ||
          acceptableSeconds !=
              acceptableMicroseconds! ~/ Duration.microsecondsPerSecond ||
          validSeconds !=
              validMicroseconds! ~/ Duration.microsecondsPerSecond ||
          (percentage - precise).abs() > 1.0) {
        return _unavailable(
          'Posture Score',
          calculation,
          'Precise posture durations are missing or inconsistent.',
        );
      }
      score = precise;
    }
    return ProvisionalComponentScore(
      label: 'Posture Score',
      score: score,
      measurement:
          '${score.toStringAsFixed(2)}% acceptable across $validSeconds valid analysis seconds',
      calculation: calculation,
      category: visualCategory(score),
    );
  }

  static ProvisionalComponentScore _cameraFacing({
    required int? percentage,
    required int? facingSeconds,
    required int? validMilliseconds,
    required int? facingMicroseconds,
    required int? validMicroseconds,
    required Duration duration,
    required bool enabled,
    required bool isDemo,
    required PerformanceScoringPolicy policy,
  }) {
    const calculation =
        '100 × estimated camera-facing time ÷ valid face-analysis time. This estimates head direction, not eye contact or engagement.';
    if (isDemo) {
      return _unavailable('Camera-Facing Score', calculation, 'Demo record');
    }
    if (!enabled) {
      return _unavailable(
        'Camera-Facing Score',
        calculation,
        'Camera-facing monitoring was disabled.',
      );
    }
    if (duration.inMicroseconds <= 0) {
      return _unavailable(
        'Camera-Facing Score',
        calculation,
        'The rehearsal duration is not positive.',
      );
    }
    if (percentage == null ||
        facingSeconds == null ||
        validMilliseconds == null ||
        validMilliseconds < policy.minimumValidFaceMilliseconds) {
      return _unavailable(
        'Camera-Facing Score',
        calculation,
        'At least ${(policy.minimumValidFaceMilliseconds / 1000).toStringAsFixed(1)} seconds of valid face analysis and its measured durations are required. This is an operational availability floor, not a validated grading-coverage rule.',
      );
    }
    if (!_validScore(percentage.toDouble()) ||
        facingSeconds < 0 ||
        facingSeconds * Duration.millisecondsPerSecond > validMilliseconds ||
        validMilliseconds > duration.inMilliseconds) {
      return _unavailable(
        'Camera-Facing Score',
        calculation,
        'The stored camera-facing measurement is inconsistent.',
      );
    }
    final derived =
        facingSeconds *
        Duration.millisecondsPerSecond /
        validMilliseconds *
        100;
    // Facing seconds are stored as whole seconds, so short valid windows can
    // legitimately differ by more than one point after persistence.
    final roundingTolerance =
        100 * Duration.millisecondsPerSecond / validMilliseconds + 1;
    if ((derived - percentage).abs() > roundingTolerance) {
      return _unavailable(
        'Camera-Facing Score',
        calculation,
        'The stored camera-facing percentage does not match its measured durations.',
      );
    }
    double score = percentage.toDouble();
    if (facingMicroseconds != null || validMicroseconds != null) {
      final precise = preciseVisualScore(
        numeratorMicroseconds: facingMicroseconds,
        denominatorMicroseconds: validMicroseconds,
        duration: duration,
        minimumValidDuration: Duration(
          milliseconds: policy.minimumValidFaceMilliseconds,
        ),
      );
      if (precise == null ||
          facingSeconds !=
              facingMicroseconds! ~/ Duration.microsecondsPerSecond ||
          validMilliseconds !=
              validMicroseconds! ~/ Duration.microsecondsPerMillisecond ||
          (percentage - precise).abs() > 1.0) {
        return _unavailable(
          'Camera-Facing Score',
          calculation,
          'Precise camera-facing durations are missing or inconsistent.',
        );
      }
      score = precise;
    }
    return ProvisionalComponentScore(
      label: 'Camera-Facing Score',
      score: score,
      measurement:
          '${score.toStringAsFixed(2)}% facing across ${(validMilliseconds / 1000).toStringAsFixed(1)} valid analysis seconds',
      calculation: calculation,
      category: visualCategory(score),
    );
  }

  static ProvisionalComponentScore _formulaResult({
    required String label,
    required String measurement,
    required String calculation,
    required double value,
  }) {
    if (!_validScore(value)) {
      return _unavailable(
        label,
        calculation,
        'The configured formula returned an invalid score.',
        measurement: measurement,
      );
    }
    return ProvisionalComponentScore(
      label: label,
      score: value,
      measurement: measurement,
      calculation: calculation,
    );
  }

  static ProvisionalComponentScore _unavailable(
    String label,
    String calculation,
    String reason, {
    String measurement = 'Not available',
  }) => ProvisionalComponentScore(
    label: label,
    score: null,
    measurement: measurement,
    calculation: calculation,
    unavailableReason: reason,
  );

  static double? weightedOverall({
    required double? pace,
    required double? fillers,
    required double? posture,
    required double? cameraFacing,
  }) {
    final values = [pace, fillers, posture, cameraFacing];
    if (values.any((value) => value == null || !_validScore(value))) {
      return null;
    }
    return pace! * paceWeight +
        fillers! * fillerWeight +
        posture! * postureWeight +
        cameraFacing! * cameraFacingWeight;
  }

  /// Exact tracked durations in a single unit; legacy rounded ratios are not
  /// used to reconstruct precision for overall scoring.
  static double? preciseVisualScore({
    required int? numeratorMicroseconds,
    required int? denominatorMicroseconds,
    required Duration duration,
    required Duration minimumValidDuration,
  }) {
    if (numeratorMicroseconds == null ||
        denominatorMicroseconds == null ||
        duration <= Duration.zero ||
        minimumValidDuration <= Duration.zero ||
        numeratorMicroseconds < 0 ||
        denominatorMicroseconds < minimumValidDuration.inMicroseconds ||
        numeratorMicroseconds > denominatorMicroseconds ||
        denominatorMicroseconds > duration.inMicroseconds) {
      return null;
    }
    return 100.0 * numeratorMicroseconds / denominatorMicroseconds;
  }

  /// Table 7's documented visual-analysis categories. Applying these decimal
  /// boundaries is provisional and does not identify a specific posture type.
  static String? visualCategory(double? score) {
    if (score == null || !_validScore(score)) return null;
    if (score >= 90) return 'Excellent';
    if (score >= 70) return 'Good';
    if (score >= 50) return 'Needs Improvement';
    return 'Poor';
  }

  static bool _validScore(double? value) =>
      value != null && value.isFinite && value >= 0 && value <= 100;

  static String _oneDecimal(double value) => value.toStringAsFixed(1);
}
