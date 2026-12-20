import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:speaksync_prototype/services/deepinfra_transcription_service.dart';
import 'package:speaksync_prototype/services/filler_analysis.dart';
import 'package:speaksync_prototype/services/groq_transcription_service.dart';
import 'package:speaksync_prototype/services/performance_scoring.dart';
import 'package:speaksync_prototype/services/speaking_pace.dart';
import 'package:speaksync_prototype/services/transcription_audio_evidence.dart';
import 'package:speaksync_prototype/services/wav_audio.dart';

void main() {
  late Directory directory;
  late String path;
  late int requests;
  late Map<String, dynamic> response;
  late DeepInfraTranscriptionService service;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('silence-test-');
    path = '${directory.path}/test.wav';
    requests = 0;
    response = {'text': 'Thank you for watching!'};
    service = DeepInfraTranscriptionService(
      apiKey: 'test-only',
      maxRetries: 0,
      client: MockClient((_) async {
        requests++;
        return http.Response(jsonEncode(response), 200);
      }),
    );
  });
  tearDown(() async {
    service.dispose();
    await directory.delete(recursive: true);
  });

  Map<String, dynamic> segment(
    double start,
    double end,
    String text, {
    double? noSpeech,
    double? logprob,
  }) => {
    'start': start,
    'end': end,
    'text': text,
    'no_speech_prob': ?noSpeech,
    'avg_logprob': ?logprob,
  };

  // Synthetic changing samples, NOT actual human speech. Cloud responses
  // are fixtures; these tests cannot establish real speech recognition.
  Uint8List signal(List<bool> active, {int amplitude = 2, bool noise = false}) {
    final data = ByteData(active.length * WavAudio.bytesPerSecond);
    final random = math.Random(42);
    for (var i = 0; i < data.lengthInBytes ~/ 2; i++) {
      if (active[i ~/ WavAudio.sampleRate]) {
        final value = noise
            ? random.nextInt(2 * amplitude + 1) - amplitude
            : (math.sin(i * 2 * math.pi * 180 / WavAudio.sampleRate) *
                      amplitude)
                  .round();
        data.setInt16(i * 2, value, Endian.little);
      }
    }
    return data.buffer.asUint8List();
  }

  test('silent WAV skips HTTP and yields unavailable speech scores', () async {
    await WavAudio.writeChunk(path, signal([false, false, false]));
    await expectLater(
      service.transcribe(path),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.type,
          'type',
          TranscriptionFailureType.emptyTranscript,
        ),
      ),
    );
    expect(requests, 0);
    const duration = Duration(seconds: 3);
    final pace = SpeakingPace.fromTranscript(null, duration);
    final fillers = FillerAnalysis.fromTranscript(null, duration);
    expect(pace.totalWords, 0);
    expect(pace.wordsPerMinute, isNull);
    expect(
      PerformanceScoring.proportionalPaceScore(pace.wordsPerMinute),
      isNull,
    );
    expect(fillers.perMinute, isNull);
    expect(
      PerformanceScoring.finalFillerScore(fillers, duration, enabled: true),
      isNull,
    );
  });

  test('missing samples are not intentional silence', () async {
    await WavAudio.writeChunk(path, Uint8List(0));
    await expectLater(
      service.transcribe(path),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.type,
          'type',
          TranscriptionFailureType.missingAudio,
        ),
      ),
    );
    expect(requests, 0);
  });

  test(
    'noise-only fixture uses combined Whisper confidence, not phrase blacklist',
    () async {
      await WavAudio.writeChunk(
        path,
        signal([true, true], amplitude: 100, noise: true),
      );
      response['segments'] = [
        segment(0, 2, response['text'], noSpeech: .95, logprob: -1.5),
      ];
      await expectLater(
        service.transcribe(path),
        throwsA(
          isA<TranscriptionException>().having(
            (e) => e.type,
            'type',
            TranscriptionFailureType.emptyTranscript,
          ),
        ),
      );
      expect(requests, 1);
    },
  );

  test(
    'leading, trailing and internal silence removed from text, not time',
    () async {
      await WavAudio.writeChunk(
        path,
        signal([false, true, false, true, false]),
      );
      response = {
        'text':
            'Thank you for watching! kuan kuan Thank you for watching! ano practice Thank you for watching!',
        'segments': [
          segment(0, 1, 'Thank you for watching!'),
          segment(1, 2, 'kuan kuan'),
          segment(2, 3, 'Thank you for watching!'),
          segment(3, 4, 'ano practice'),
          segment(4, 5, 'Thank you for watching!'),
        ],
      };
      final text = await service.transcribe(path);
      expect(text, 'kuan kuan ano practice');
      const duration = Duration(seconds: 5);
      final pace = SpeakingPace.fromTranscript(text, duration);
      final fillers = FillerAnalysis.fromTranscript(text, duration);
      expect(pace.totalWords, 4);
      expect(pace.wordsPerMinute, closeTo(48, 1e-10));
      expect(fillers.counts, {'kuan': 2, 'ano': 1});
      expect(fillers.perMinute, closeTo(36, 1e-10));
      final paceScore = PerformanceScoring.proportionalPaceScore(
        pace.wordsPerMinute,
      );
      final fillerScore = PerformanceScoring.finalFillerScore(
        fillers,
        duration,
        enabled: true,
      );
      expect(paceScore, closeTo(100 * 48 / 140, 1e-10));
      expect(fillerScore, 0);
      expect(
        PerformanceScoring.weightedOverall(
          pace: paceScore,
          fillers: fillerScore,
          posture: 80,
          cameraFacing: 90,
        ),
        closeTo(100 * 48 / 140 * .25 + 20 + 18, 1e-10),
      );
      expect(requests, 1);
    },
  );

  test('genuine phrase in quiet changing audio is preserved', () async {
    await WavAudio.writeChunk(path, signal([true]));
    response['segments'] = [
      segment(0, 1, response['text'], noSpeech: .95, logprob: -.2),
    ];
    expect(await service.transcribe(path), 'Thank you for watching!');
  });

  test('quiet short fillers and intentional repetition survive', () async {
    await WavAudio.writeChunk(path, signal([true, true]));
    response = {
      'text': "ku'an kuan kanang mura'g bitaw ano parang",
      'segments': [segment(0, 2, "ku'an kuan kanang mura'g bitaw ano parang")],
    };
    final text = await service.transcribe(path);
    expect(
      FillerAnalysis.fromTranscript(text, const Duration(seconds: 2)).counts,
      {'kuan': 2, 'kanang': 1, "mura'g": 1, 'bitaw': 1, 'ano': 1, 'parang': 1},
    );
  });

  test(
    'same timed occurrence removed, separate repetitions retained',
    () async {
      await WavAudio.writeChunk(path, signal([true, true]));
      response = {
        'text': 'kuan kuan kuan',
        'words': [
          {'word': 'kuan', 'start': .1, 'end': .3},
          {'word': 'kuan', 'start': .1, 'end': .3},
          {'word': 'kuan', 'start': 1.1, 'end': 1.3},
        ],
      };
      final result = await service.transcribeWithWordTimestamps(path);
      expect(result.text, 'kuan kuan');
      expect(result.words, hasLength(2));
    },
  );

  test(
    'incomplete optional evidence does not erase actual transcript',
    () async {
      await WavAudio.writeChunk(path, signal([true]));
      response['segments'] = [
        segment(0, 1, 'Thank you', noSpeech: .99, logprob: -2),
      ];
      expect(await service.transcribe(path), 'Thank you for watching!');
    },
  );

  test('constant offset is silent; very quiet changing samples are not', () {
    final flat = Uint8List(32000)..fillRange(0, 32000, 1);
    expect(TranscriptionAudioEvidence(flat).isSilent(), isTrue);
    expect(
      TranscriptionAudioEvidence(signal([true], amplitude: 1)).isSilent(),
      isFalse,
    );
  });

  test('word timing remains usable when punctuation is omitted', () async {
    await WavAudio.writeChunk(path, signal([true, true]));
    response = {
      'text': 'Kuan, kuan!',
      'words': [
        {'word': 'Kuan', 'start': .1, 'end': .3},
        {'word': 'kuan', 'start': 1.1, 'end': 1.3},
      ],
    };
    final result = await service.transcribeWithWordTimestamps(path);
    expect(result.text, 'Kuan, kuan!');
    expect(result.words, hasLength(2));
  });
}
