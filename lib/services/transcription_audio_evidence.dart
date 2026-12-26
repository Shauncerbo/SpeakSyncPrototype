import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'wav_audio.dart';

/// Checks the original PCM without trimming, rescaling or changing its timing.
class TranscriptionAudioEvidence {
  TranscriptionAudioEvidence(this.pcm)
    : _background = _SteadyBackground.analyze(pcm);
  TranscriptionAudioEvidence._scanned(this.pcm, this._background);

  // Keep live capture responsive. Use the synchronous path only for clips
  // too short to estimate a background. Return just the per-frame decisions.
  static Future<TranscriptionAudioEvidence> scan(Uint8List audio) async {
    if (audio.length <
        _SteadyBackground._baselineFrames * _SteadyBackground._frame * 2) {
      return TranscriptionAudioEvidence(audio);
    }
    final background = await Isolate.run(
      () => _SteadyBackground.analyze(audio),
    );
    return TranscriptionAudioEvidence._scanned(audio, background);
  }

  final Uint8List pcm;
  final _SteadyBackground? _background;

  double get durationSeconds => pcm.length / WavAudio.bytesPerSecond;

  /// Reject only digital silence or intervals consistent with the recording's
  /// steady background. Unknown or out-of-bounds intervals are not silence.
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
      if (data.getInt16(index * 2, Endian.little) != initial) {
        return _background?.covers(first, last) ?? false;
      }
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
    return scan(Uint8List.sublistView(bytes, 44));
  }
}

/// A conservative stationary-noise heuristic, not a calibrated speech model.
/// Compare frames within this recording, never against a fixed volume gate.
class _SteadyBackground {
  _SteadyBackground(this._active);
  final Uint8List _active;

  static const _frame = WavAudio.sampleRate ~/ 25; // 40 ms
  static const _baselineFrames = 20; // 800 ms of steady background

  bool covers(int first, int last) {
    for (var i = first ~/ _frame; i <= (last - 1) ~/ _frame; i++) {
      if (_active[i] != 0) return false;
    }
    return true;
  }

  static _SteadyBackground? analyze(Uint8List pcm) {
    if (pcm.length.isOdd) return null;
    final samples = pcm.length ~/ 2;
    final count = samples ~/ _frame;
    if (count < _baselineFrames) return null;
    final data = ByteData.sublistView(pcm);
    final powers = Float64List(count);
    final voiced = Uint8List(count);
    final band = Float64List(_frame ~/ 8);
    double? floor;
    var run = 0;
    var sum = 0.0;
    for (var i = 0; i < count; i++) {
      // Average eight samples at a time (2 kHz), then difference successive
      // averages to reduce DC and low motor rumble relative to vocal changes.
      var offset = i * _frame * 2;
      var previous = 0;
      var power = 0.0;
      for (var j = 0; j < band.length; j++) {
        var value = 0;
        for (var k = 0; k < 8; k++) {
          value += data.getInt16(offset, Endian.little);
          offset += 2;
        }
        final delta = j == 0 ? 0 : value - previous;
        previous = value;
        band[j] = delta.toDouble();
        power += delta * delta;
      }
      powers[i] = power;
      if (power == 0 || _periodic(band)) {
        if (power > 0) voiced[i] = 1;
        run = 0;
        sum = 0;
        continue;
      }
      // Only learn from sustained, non-periodic, relatively stable frames.
      // A factor of two in power is ~3 dB. Reset on a larger excursion.
      if (run > 0 && (power * run > 2 * sum || 2 * power * run < sum)) {
        run = 0;
        sum = 0;
      }
      sum += power;
      run++;
      if (run >= _baselineFrames) {
        final mean = sum / run;
        if (floor == null || mean < floor) floor = mean;
        sum -= powers[i - _baselineFrames + 1];
        run--;
      }
    }
    if (floor == null) return null;
    final active = Uint8List((samples + _frame - 1) ~/ _frame);
    var previous = false;
    for (var i = 0; i < count; i++) {
      // Require adjacent frames so an isolated click is not a word. Keep
      // quiet periodic syllables even below the estimated noise floor.
      final candidate = voiced[i] != 0 || powers[i] > 2 * floor;
      if (candidate && previous) {
        active[i - 1] = active[i] = 1;
      }
      previous = candidate;
    }
    return _SteadyBackground(active);
  }

  // Look for a repeating waveform (roughly 80–400 Hz) rather than loudness.
  // Require a trough first so slow, correlated rumble isn't a pitch peak.
  static bool _periodic(Float64List frame) {
    var trough = false;
    for (var lag = 1; lag <= 25; lag++) {
      var cross = 0.0;
      var energy = 0.0;
      for (var i = lag; i < frame.length; i++) {
        final a = frame[i], b = frame[i - lag];
        cross += a * b;
        energy += a * a + b * b;
      }
      if (cross < 0) trough = true;
      if (trough && lag >= 5 && 2 * cross > .6 * energy) return true;
    }
    return false;
  }
}
