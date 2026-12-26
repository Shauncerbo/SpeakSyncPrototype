/// Dictionary matches in the existing transcript, not contextual speech AI.
class FillerAnalysis {
  FillerAnalysis._(this.hasTranscript, this.offsets, this.duration);

  // Whole-word spellings shared by the rehearsal and accuracy evaluator.
  static const localizedSpellings = {
    'kwan': 'kuan',
    "ku'an": 'kuan',
    'kuwan': 'kuan',
    'murag': "mura'g",
    'morag': "mura'g",
    "mora'g": "mura'g",
    'btaw': 'bitaw',
  };

  factory FillerAnalysis.fromTranscript(String? transcript, Duration duration) {
    final normalized = normalizeTranscript(transcript);
    final tokens = RegExp(
      r"[\p{L}\p{N}]+(?:'[\p{L}\p{N}]+)*",
      unicode: true,
    ).allMatches(normalized).toList();
    final offsets = <String, List<int>>{};
    for (var index = 0; index < tokens.length; index++) {
      final raw = tokens[index].group(0)!;
      final token = localizedSpellings[raw] ?? raw;
      String? filler;
      if (RegExp(r'^um+$').hasMatch(token)) {
        filler = 'um';
      } else if (RegExp(r'^uh+m+$').hasMatch(token)) {
        filler = 'uhm';
      } else if (RegExp(r'^ah+$').hasMatch(token)) {
        filler = 'ah';
      } else if (const {
        'ano',
        'parang',
        'kasi',
        'bale',
        'kumbaga',
        'kuan',
        'kanang',
        'bitaw',
        "mura'g",
      }.contains(token)) {
        filler = token;
      }
      if (filler != null) {
        offsets.putIfAbsent(filler, () => []).add(tokens[index].start);
      }
    }
    return FillerAnalysis._(
      tokens.isNotEmpty,
      Map.unmodifiable(
        offsets.map(
          (key, value) => MapEntry(key, List<int>.unmodifiable(value)),
        ),
      ),
      duration,
    );
  }

  static String normalizeTranscript(String? transcript) => (transcript ?? '')
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll('‘', "'");

  final bool hasTranscript;

  /// Zero-based Dart string offsets in the normalized transcript.
  final Map<String, List<int>> offsets;
  final Duration duration;

  Map<String, int> get counts => Map.unmodifiable(
    offsets.map((word, positions) => MapEntry(word, positions.length)),
  );
  int get total =>
      offsets.values.fold(0, (sum, positions) => sum + positions.length);
  double? get perMinute => !hasTranscript || duration.inMicroseconds <= 0
      ? null
      : total / (duration.inMicroseconds / Duration.microsecondsPerMinute);
  String get classification {
    final rate = perMinute;
    if (rate == null) return 'Not available';
    // Continuous equivalents of the requested integer bands; do not round first.
    if (rate < 2) return 'Very Low';
    if (rate < 6) return 'Low';
    if (rate < 12) return 'Elevated';
    return 'High';
  }
}
