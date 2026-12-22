import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'groq_transcription_service.dart';
import 'transcription_audio_evidence.dart';
import 'speech_transcript.dart';

/// DeepInfra uses the existing transcript interface so live feedback and the
/// authoritative final transcript keep their established consumers.
class DeepInfraTranscriptionService extends GroqTranscriptionService {
  DeepInfraTranscriptionService({
    required super.apiKey,
    super.client,
    this.requestTimeout = const Duration(seconds: 90),
    this.maxRetries = 1,
    this.retryDelay = const Duration(milliseconds: 500),
  }) : _key = apiKey.trim(),
       _http = client ?? http.Client(),
       _ownsHttp = client == null;

  static final endpoint = Uri.parse(
    'https://api.deepinfra.com/v1/openai/audio/transcriptions',
  );
  static const model = 'openai/whisper-large-v3';
  // A local safety cap, not a claim about DeepInfra's upload limit. Fifteen
  // minutes of the app's 16 kHz mono PCM16 WAV is approximately 28.8 MB.
  static const maximumAudioBytes = 32 * 1024 * 1024;
  final String _key;
  final http.Client _http;
  final bool _ownsHttp;
  final Duration requestTimeout;
  final int maxRetries;
  final Duration retryDelay;

  @override
  Future<String> transcribe(String audioPath) async =>
      (await _send(audioPath)).text;

  @override
  Future<GroqTranscriptionResult> transcribeWithWordTimestamps(
    String audioPath,
  ) => _send(audioPath);

  Future<GroqTranscriptionResult> _send(String audioPath) async {
    try {
      if (_key.isEmpty) {
        throw const TranscriptionException(
          TranscriptionFailureType.missingApiKey,
          'DeepInfra transcription is not configured on this device.',
        );
      }
      final file = File(audioPath);
      if (audioPath.trim().isEmpty ||
          !await file.exists() ||
          await file.length() == 0) {
        throw const TranscriptionException(
          TranscriptionFailureType.missingAudio,
          'The rehearsal audio file is missing or empty.',
        );
      }
      if (!audioPath.toLowerCase().endsWith('.wav') &&
          !audioPath.toLowerCase().endsWith('.m4a')) {
        throw const TranscriptionException(
          TranscriptionFailureType.apiFailure,
          'Unsupported rehearsal audio format.',
        );
      }
      if (await file.length() > maximumAudioBytes) {
        throw const TranscriptionException(
          TranscriptionFailureType.apiFailure,
          'The rehearsal audio exceeds the app upload limit.',
        );
      }
      final evidence = await TranscriptionAudioEvidence.readAppWav(file);
      if (evidence?.pcm.isEmpty == true) {
        throw const TranscriptionException(
          TranscriptionFailureType.missingAudio,
          'The rehearsal audio contains no captured samples.',
        );
      }
      if (evidence?.isSilent() == true) {
        throw const TranscriptionException(
          TranscriptionFailureType.emptyTranscript,
          'No speech was detected in the rehearsal audio.',
        );
      }
      for (var attempt = 0; ; attempt++) {
        final request = http.MultipartRequest('POST', endpoint)
          ..headers['Authorization'] = 'Bearer $_key'
          ..fields['model'] = model
          ..fields['temperature'] = '0'
          ..fields['response_format'] = 'verbose_json'
          ..fields['timestamp_granularities[]'] = 'word';
        // The API accepts repeated multipart fields for the two granularities.
        // MultipartFile.fromString without a filename is a second form field.
        request.files.add(
          http.MultipartFile.fromString('timestamp_granularities[]', 'segment'),
        );
        request.files.add(
          await http.MultipartFile.fromPath(
            'file',
            file.path,
            filename: audioPath.toLowerCase().endsWith('.wav')
                ? 'rehearsal.wav'
                : 'rehearsal.m4a',
          ),
        );
        final response = await http.Response.fromStream(
          await _http.send(request).timeout(requestTimeout),
        ).timeout(requestTimeout);
        final status = response.statusCode;
        if ((status == 429 || status >= 500 && status <= 599) &&
            attempt < maxRetries) {
          await Future<void>.delayed(retryDelay);
          continue;
        }
        if (status < 200 || status >= 300) {
          final message = switch (status) {
            401 || 403 =>
              'DeepInfra rejected access. Check the API key and account permissions.',
            402 => 'DeepInfra payment or account credits require attention.',
            413 => 'DeepInfra rejected the audio because it is too large.',
            415 => 'DeepInfra does not support this audio format.',
            429 => 'DeepInfra is busy or rate limited. Try again later.',
            _ => 'DeepInfra transcription failed (HTTP $status).',
          };
          throw TranscriptionException(
            TranscriptionFailureType.apiFailure,
            message,
          );
        }
        final Object? decoded;
        try {
          decoded = jsonDecode(response.body);
        } on FormatException {
          throw const TranscriptionException(
            TranscriptionFailureType.invalidResponse,
            'DeepInfra returned an unreadable response.',
          );
        }
        if (decoded is! Map || decoded['text'] is! String) {
          throw const TranscriptionException(
            TranscriptionFailureType.invalidResponse,
            'DeepInfra did not return transcript text.',
          );
        }
        final result = _supportedTranscript(decoded, evidence);
        if (result.text.isEmpty) {
          throw const TranscriptionException(
            TranscriptionFailureType.emptyTranscript,
            'No speech was detected in the rehearsal audio.',
          );
        }
        return result;
      }
    } on TranscriptionException {
      rethrow;
    } on TimeoutException {
      throw const TranscriptionException(
        TranscriptionFailureType.timeout,
        'Transcription timed out. Try again later.',
      );
    } on SocketException {
      throw const TranscriptionException(
        TranscriptionFailureType.noInternet,
        'No internet connection was available for transcription.',
      );
    } on http.ClientException {
      throw const TranscriptionException(
        TranscriptionFailureType.noInternet,
        'SpeakSync could not connect to DeepInfra.',
      );
    } on FileSystemException {
      throw const TranscriptionException(
        TranscriptionFailureType.missingAudio,
        'SpeakSync could not read the rehearsal audio file.',
      );
    } catch (_) {
      throw const TranscriptionException(
        TranscriptionFailureType.apiFailure,
        'Transcription failed. The rehearsal report can still continue.',
      );
    }
  }

  /// Whisper's reference decoder combines high no-speech probability with
  /// low token confidence (0.6 / -1.0). Do not apply either alone, or assume
  /// that DeepInfra always supplies these optional diagnostics.
  static bool _noSpeech(Map segment) {
    final probability = segment['no_speech_prob'];
    final logProbability = segment['avg_logprob'];
    return probability is num &&
        probability.isFinite &&
        probability > .6 &&
        probability <= 1 &&
        logProbability is num &&
        logProbability.isFinite &&
        logProbability < -1;
  }

  static (double, double)? _interval(Map item) {
    final start = item['start'];
    final end = item['end'];
    if (start is! num ||
        end is! num ||
        !start.isFinite ||
        !end.isFinite ||
        start < 0 ||
        end <= start) {
      return null;
    }
    return (start.toDouble(), end.toDouble());
  }

  static GroqTranscriptionResult _supportedTranscript(
    Map decoded,
    TranscriptionAudioEvidence? evidence,
  ) {
    var text = (decoded['text'] as String).trim();
    final rejected = <(double, double)>[];
    final segments = decoded['segments'];
    // Only rebuild text from a complete segment representation. Missing or
    // malformed optional metadata must not silently erase legitimate speech.
    String compact(String value) => value.replaceAll(RegExp(r'\s+'), '');
    if (segments is List &&
        segments.isNotEmpty &&
        segments.every(
          (item) =>
              item is Map && item['text'] is String && _interval(item) != null,
        ) &&
        compact(segments.map((item) => item['text'] as String).join()) ==
            compact(text)) {
      final accepted = <String>[];
      final seen = <(double, double, String)>{};
      for (final item in segments.cast<Map>()) {
        final interval = _interval(item)!;
        final segmentText = (item['text'] as String).trim();
        if (_noSpeech(item) ||
            evidence?.isSilent(start: interval.$1, end: interval.$2) == true) {
          rejected.add(interval);
        } else if (seen.add((interval.$1, interval.$2, segmentText))) {
          accepted.add(segmentText);
        }
      }
      if (accepted.length != segments.length) {
        text = accepted.join(' ').trim();
      }
    }
    final words = <GroqTranscribedWord>[];
    final seenWords = <(double, double, String)>{};
    final rawWords = decoded['words'];
    text = SpeechTranscript.clean(text);
    if (rawWords is List) {
      final parsedWords = <GroqTranscribedWord>[];
      for (final item in rawWords) {
        if (item is! Map) continue;
        final interval = _interval(item);
        final word = item['word'] ?? item['text'];
        if (interval == null || word is! String || word.trim().isEmpty) {
          continue;
        }
        parsedWords.add(
          GroqTranscribedWord(
            word: word.trim(),
            startSeconds: interval.$1,
            endSeconds: interval.$2,
          ),
        );
      }
      // Strip annotations before rejecting individual words so an annotation
      // split across word timestamps cannot survive as a partial label.
      final spoken = GroqTranscriptionResult(
        text: decoded['text'] as String,
        words: parsedWords,
      ).speechOnly();
      for (final word in spoken.words) {
        final interval = (word.startSeconds, word.endSeconds);
        final midpoint = (interval.$1 + interval.$2) / 2;
        if (rejected.any(
              (range) => midpoint >= range.$1 && midpoint < range.$2,
            ) ||
            evidence?.isSilent(start: interval.$1, end: interval.$2) == true) {
          continue;
        }
        if (seenWords.add((interval.$1, interval.$2, word.word))) {
          words.add(word);
        }
      }
      // Keep the final and timestamped forms consistent. Only use complete
      // word metadata; avoid replacing punctuation or contractions by default.
      final wordText = words.map((word) => word.word).join(' ');
      // Providers can omit punctuation from word-level metadata. Compare
      // lexical tokens, never replace the original text merely for formatting.
      String lexical(String value) => SpeechTranscript.lexical(value);
      // Word evidence can refine a retained segment even if a different
      // segment was already removed. Never restore words rejected by the
      // segment pass: the remaining lexical tokens must be a subsequence.
      bool isSubsequence(String subset, String source) {
        if (subset.isEmpty) return true;
        final wanted = subset.split(' ');
        var index = 0;
        for (final token in source.split(' ')) {
          if (token == wanted[index] && ++index == wanted.length) return true;
        }
        return false;
      }

      if (rawWords.isNotEmpty &&
          parsedWords.length == rawWords.length &&
          lexical(spoken.words.map((word) => word.word).join(' ')) ==
              lexical(spoken.text) &&
          words.length != spoken.words.length &&
          isSubsequence(lexical(wordText), lexical(text)) &&
          lexical(wordText) != lexical(text)) {
        text = wordText;
      }
      if (lexical(wordText) != lexical(text)) words.clear();
    }
    return GroqTranscriptionResult(
      text: text,
      words: List.unmodifiable(words),
    ).speechOnly();
  }

  @override
  void dispose() {
    if (_ownsHttp) _http.close();
    super.dispose();
  }
}
