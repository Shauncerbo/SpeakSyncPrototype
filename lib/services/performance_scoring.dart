import 'filler_analysis.dart';
import 'speaking_pace.dart';

/// The scoring framework is operational, but its researcher-designed rules are
/// provisional and are not academically validated.
///
/// P1 proportional pace scoring is researcher-approved for prototype use.
/// Filler point conversion remains unconfigured pending researcher approval.
class PerformanceScoringPolicy {
  const PerformanceScoringPolicy({
    this.id = 'phase4b.p1-proportional-v1',
    this.fillerFormula,
    this.fillerFormulaDescription,
    this.minimumValidPostureSeconds = 3,
    this.minimumValidFaceMilliseconds = 3000,
  });

  final String id;
  final double Function(double fillersPerMinute)? fillerFormula;
  final String? fillerFormulaDescription;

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
  });

  final String policyId;
  final ProvisionalComponentScore pace;
  final ProvisionalComponentScore fillers;
  final ProvisionalComponentScore posture;
  final ProvisionalComponentScore cameraFacing;
  final ProvisionalComponentScore overall;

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
    double? proportionalPaceScore,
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
    );
    final fillerResult = _fillers(
      fillers: fillers,
      duration: sessionDuration,
      enabled: monitorFillers,
      isDemo: isDemo,
      policy: policy,
    );
    final postureResult = _posture(
      percentage: posturePercentage,
      acceptableSeconds: goodPostureSeconds,
      validSeconds: validPostureSeconds,
      duration: sessionDuration,
      enabled: monitorPosture,
      isDemo: isDemo,
      policy: policy,
    );
    final cameraResult = _cameraFacing(
      percentage: cameraFacingPercentage,
      facingSeconds: cameraFacingSeconds,
      validMilliseconds: validFaceMilliseconds,
      duration: sessionDuration,
      enabled: monitorCameraFacing,
      isDemo: isDemo,
      policy: policy,
    );
    final overallValue = weightedOverall(
      pace: paceResult.score,
      fillers: fillerResult.score,
      posture: postureResult.score,
      cameraFacing: cameraResult.score,
    );
    final unavailable = [
      if (!paceResult.isAvailable) 'Pace Score',
      if (!fillerResult.isAvailable) 'Filler Score',
      if (!postureResult.isAvailable) 'Posture Score',
      if (!cameraResult.isAvailable) 'Camera-Facing Score',
    ];
    final overall = ProvisionalComponentScore(
      label: 'Overall Score',
      score: overallValue,
      measurement: overallValue == null
          ? 'Incomplete four-component score set'
          : '${_oneDecimal(overallValue)} out of 100',
      calculation:
          '(Pace × 25%) + (Filler × 30%) + (Posture × 25%) + (Camera-Facing × 20%)',
      unavailableReason: overallValue == null
          ? 'Not available because ${unavailable.join(', ')} ${unavailable.length == 1 ? 'is' : 'are'} unavailable. Missing scores are never treated as zero or reweighted.'
          : null,
    );
    return PerformanceScoringSummary(
      policyId: policy.id,
      pace: paceResult,
      fillers: fillerResult,
      posture: postureResult,
      cameraFacing: cameraResult,
      overall: overall,
    );
  }

  static ProvisionalComponentScore _pace({
    required SpeakingPace pace,
    required Duration duration,
    required bool enabled,
    required bool isDemo,
    required double? storedScore,
  }) {
    const calculation =
        'P1: below 120 WPM = 100 × (WPM ÷ 120); 120–160 WPM = 100; above 160 WPM = 100 × (160 ÷ WPM). Uses final transcript WPM.';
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
    final score = wpm < 120
        ? 100 * (wpm / 120)
        : wpm <= 160
        ? 100.0
        : 100 * (160 / wpm);
    return score.clamp(0.0, 100.0).toDouble();
  }

  static ProvisionalComponentScore _fillers({
    required FillerAnalysis fillers,
    required Duration duration,
    required bool enabled,
    required bool isDemo,
    required PerformanceScoringPolicy policy,
  }) {
    const calculation =
        'Uses final transcript filler occurrences ÷ actual rehearsal minutes. The manuscript defines frequency categories but has conflicting illustrative point values.';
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
    if (duration.inMicroseconds <= 0) {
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
    final formula = policy.fillerFormula;
    if (formula == null) {
      return _unavailable(
        'Filler-Word Score',
        calculation,
        'The numerical filler-frequency-to-score formula awaits researcher approval.',
        measurement: measurement,
      );
    }
    return _formulaResult(
      label: 'Filler-Word Score',
      measurement: measurement,
      calculation: policy.fillerFormulaDescription ?? calculation,
      value: formula(rate),
    );
  }

  static ProvisionalComponentScore _posture({
    required int? percentage,
    required int? acceptableSeconds,
    required int? validSeconds,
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
    final score = percentage.toDouble();
    return ProvisionalComponentScore(
      label: 'Posture Score',
      score: score,
      measurement:
          '$percentage% acceptable across $validSeconds valid analysis seconds',
      calculation: calculation,
      category: visualCategory(score),
    );
  }

  static ProvisionalComponentScore _cameraFacing({
    required int? percentage,
    required int? facingSeconds,
    required int? validMilliseconds,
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
    final score = percentage.toDouble();
    return ProvisionalComponentScore(
      label: 'Camera-Facing Score',
      score: score,
      measurement:
          '$percentage% facing across ${(validMilliseconds / 1000).toStringAsFixed(1)} valid analysis seconds',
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
