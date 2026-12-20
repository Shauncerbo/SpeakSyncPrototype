import 'dart:io';
import 'dart:typed_data';

import 'wav_audio.dart';

/// Conservative evidence of digital silence, not a voice classifier.
/// Constant PCM (including DC offset) contains no changing acoustic signal.
/// Do not gate variable audio by loudness: soft speech can be very quiet.
class TranscriptionAudioEvidence {
  TranscriptionAudioEvidence(this.pcm);

  final Uint8List pcm;

  double get durationSeconds => pcm.length / WavAudio.bytesPerSecond;

  /// Only reject an interval entirely contained in the captured samples.
  bool isSilent({double start = 0, double? end}) {
    final stop = end ?? durationSeconds;
    if (!start.isFinite ||
        !stop.isFinite ||
        start < 0 ||
        stop > durationSeconds ||
        stop <= start ||
        pcm.length.isOdd) {
      return false;
    }
    final first = (start * WavAudio.sampleRate).floor();
    final last = (stop * WavAudio.sampleRate).ceil();
    if (last - first < 2 || last * 2 > pcm.length) return false;
    final data = ByteData.sublistView(pcm);
    final initial = data.getInt16(first * 2, Endian.little);
    for (var index = first + 1; index < last; index++) {
      if (data.getInt16(index * 2, Endian.little) != initial) return false;
    }
    return true;
  }

  /// Inspect the exact WAV format produced by SpeakSync. Other formats (e.g.
  /// the AAC fallback or external WAV layouts) have unknown local evidence.
  static Future<TranscriptionAudioEvidence?> readAppWav(File file) async {
    if (!file.path.toLowerCase().endsWith('.wav')) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length < 44 || (bytes.length - 44).isOdd) return null;
    final expected = WavAudio.header(bytes.length - 44);
    for (var i = 0; i < expected.length; i++) {
      if (bytes[i] != expected[i]) return null;
    }
    return TranscriptionAudioEvidence(Uint8List.sublistView(bytes, 44));
  }
}
