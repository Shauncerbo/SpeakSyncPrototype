import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:speaksync_prototype/services/deepinfra_transcription_service.dart';
import 'package:speaksync_prototype/services/groq_transcription_service.dart';

void main() {
  late Directory dir;
  late File audio;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deepinfra-test-');
    audio = File('${dir.path}${Platform.pathSeparator}test.wav');
    await audio.writeAsBytes([1, 2, 3]);
  });
  tearDown(() async => dir.delete(recursive: true));

  for (final live in [false, true]) {
    test(
      '${live ? 'live' : 'final'} uses one DeepInfra multipart request with automatic language',
      () async {
        var count = 0;
        late http.Request sent;
        final service = DeepInfraTranscriptionService(
          apiKey: 'test-key',
          client: MockClient((request) async {
            count++;
            sent = request;
            return http.Response(
              jsonEncode({'text': 'Hello, kuan, magandang araw.'}),
              200,
            );
          }),
          maxRetries: 0,
        );
        final result = live
            ? (await service.transcribeWithWordTimestamps(audio.path)).text
            : await service.transcribe(audio.path);
        expect(result, 'Hello, kuan, magandang araw.');
        expect(count, 1);
        expect(sent.url, DeepInfraTranscriptionService.endpoint);
        expect(sent.method, 'POST');
        expect(sent.headers['authorization'], 'Bearer test-key');
        final body = utf8.decode(sent.bodyBytes);
        expect(body, contains('name="file"'));
        expect(body, contains('openai/whisper-large-v3'));
        expect(body, contains('name="temperature"'));
        expect(body, contains('name="response_format"'));
        expect(body, contains('verbose_json'));
        expect(body, contains('name="timestamp_granularities[]"'));
        expect(body, isNot(contains('name="language"')));
        expect(body, isNot(contains('name="prompt"')));
      },
    );
  }
  test('missing key makes no request', () async {
    var count = 0;
    final service = DeepInfraTranscriptionService(
      apiKey: '',
      client: MockClient((_) async {
        count++;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      service.transcribe(audio.path),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.type,
          'type',
          TranscriptionFailureType.missingApiKey,
        ),
      ),
    );
    expect(count, 0);
  });
  for (final status in [401, 402, 403, 413, 415, 429, 500]) {
    test('HTTP $status is handled without leaking response contents', () async {
      var requests = 0;
      final service = DeepInfraTranscriptionService(
        apiKey: 'test-key',
        maxRetries: 0,
        client: MockClient((_) async {
          requests++;
          return http.Response('sensitive', status);
        }),
      );
      await expectLater(
        service.transcribe(audio.path),
        throwsA(
          isA<TranscriptionException>()
              .having(
                (e) => e.type,
                'type',
                TranscriptionFailureType.apiFailure,
              )
              .having(
                (e) => e.message,
                'message',
                isNot(contains('sensitive')),
              ),
        ),
      );
      expect(requests, 1);
    });
  }
  test('one bounded retry for rate limiting', () async {
    var requests = 0;
    final service = DeepInfraTranscriptionService(
      apiKey: 'test-key',
      retryDelay: Duration.zero,
      client: MockClient((_) async {
        requests++;
        return requests == 1
            ? http.Response('', 429)
            : http.Response('{"text":"ok"}', 200);
      }),
    );
    expect(await service.transcribe(audio.path), 'ok');
    expect(requests, 2);
  });
  for (final response in ['not-json', '{}', '{"text":""}']) {
    test('invalid or empty response is unavailable', () async {
      final service = DeepInfraTranscriptionService(
        apiKey: 'test-key',
        client: MockClient((_) async => http.Response(response, 200)),
      );
      await expectLater(
        service.transcribe(audio.path),
        throwsA(isA<TranscriptionException>()),
      );
    });
  }
  test('timeout is not retried', () async {
    var requests = 0;
    final service = DeepInfraTranscriptionService(
      apiKey: 'test-key',
      requestTimeout: const Duration(milliseconds: 10),
      client: MockClient((_) async {
        requests++;
        throw TimeoutException('timeout');
      }),
    );
    await expectLater(
      service.transcribe(audio.path),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.type,
          'type',
          TranscriptionFailureType.timeout,
        ),
      ),
    );
    expect(requests, 1);
  });
}
