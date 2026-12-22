/// Removes only explicit, conventional non-speech annotations from newly
/// recognized text. Unmarked words, unknown bracket contents, repetitions and
/// code-switching are retained. Historical saved transcripts are not modified.
abstract final class SpeechTranscript {
  static const _labels =
      r'(?:blank[_ ]audio|silence|pause|music|background music|background noise|noise|applause|clapping|laughter|laughing|laughs|cough|coughing|breathing|sigh|sighs|inaudible|unintelligible|no speech)';
  static final _annotations = RegExp(
    '\\[\\s*$_labels\\s*\\]|\\(\\s*$_labels\\s*\\)',
    caseSensitive: false,
  );

  static Iterable<Match> annotations(String text) =>
      _annotations.allMatches(text);

  static String clean(String text) {
    final cleaned = !_annotations.hasMatch(text)
        ? text.trim()
        : text
              .replaceAll(_annotations, ' ')
              .replaceAll(RegExp(r'[ \t]+'), ' ')
              .trim();
    return RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(cleaned)
        ? cleaned
        : '';
  }

  /// Alignment only; does not change the published transcript or scoring
  /// tokenization. Punctuation/typographic apostrophe differences are allowed
  /// when checking whether timing metadata covers the same spoken words.
  static String lexical(String text) =>
      RegExp(r"[\p{L}\p{M}\p{N}]+(?:'[\p{L}\p{M}\p{N}]+)*", unicode: true)
          .allMatches(
            text
                .toLowerCase()
                .replaceAll('\u2018', "'")
                .replaceAll('\u2019', "'"),
          )
          .map((match) => match.group(0))
          .join(' ');
}
