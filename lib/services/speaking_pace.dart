/// Transcript-based delivery rate. Numerical scoring is kept in
/// `performance_scoring.dart` so live pace feedback and final scoring cannot
/// accidentally use different formulas.
class SpeakingPace {
  static const double targetMinimumWpm = 140;
  static const double targetMaximumWpm = 170;
  static const String targetRangeLabel = '140–170 WPM';
  const SpeakingPace._(this.totalWords, this.wordsPerMinute);

  factory SpeakingPace.fromTranscript(String? transcript, Duration duration) {
    // Keep contractions and hyphenated Filipino/Bisaya words together.
    // Punctuation-only tokens are not recognized words.
    final words = RegExp(
      r"[\p{L}\p{N}][\p{L}\p{M}\p{N}]*(?:['’\-][\p{L}\p{N}][\p{L}\p{M}\p{N}]*)*",
      unicode: true,
    ).allMatches(transcript ?? '').length;
    final minutes = duration.inMicroseconds / Duration.microsecondsPerMinute;
    return SpeakingPace._(
      words,
      words == 0 || minutes <= 0 ? null : words / minutes,
    );
  }

  final int totalWords;
  final double? wordsPerMinute;

  String get classification => classifyWordsPerMinute(wordsPerMinute);

  static String classifyWordsPerMinute(double? wpm) {
    if (wpm == null || !wpm.isFinite || wpm <= 0) return 'Not available';
    if (wpm < targetMinimumWpm) return 'Slow';
    if (wpm <= targetMaximumWpm) return 'Target / Effective';
    return 'Fast';
  }

  String get unavailableReason => totalWords == 0
      ? 'No recognized transcript words.'
      : 'Session duration must be greater than zero.';
}
