import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'groq_transcription_service.dart';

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
  Future<String> transcribe(String audioPath) => _send(audioPath);

  @override
  Future<GroqTranscriptionResult> transcribeWithWordTimestamps(
    String audioPath,
  ) async => GroqTranscriptionResult(text: await _send(audioPath));

  Future<String> _send(String audioPath) async {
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
      for (var attempt = 0; ; attempt++) {
        final request = http.MultipartRequest('POST', endpoint)
          ..headers['Authorization'] = 'Bearer $_key'
          ..fields['model'] = model
          ..fields['temperature'] = '0'
          ..fields['response_format'] = 'json';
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
        final text = (decoded['text'] as String).trim();
        if (text.isEmpty) {
          throw const TranscriptionException(
            TranscriptionFailureType.emptyTranscript,
            'No speech was detected in the rehearsal audio.',
          );
        }
        return text;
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

  @override
  void dispose() {
    if (_ownsHttp) _http.close();
    super.dispose();
  }
}
