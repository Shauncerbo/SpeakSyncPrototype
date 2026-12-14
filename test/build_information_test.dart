import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/services/build_information.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.speaksync.speaksync_prototype/build_info');
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test(
    'reports embedded Android build information and current policy',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => {
              'version': '1.0.0',
              'buildNumber': '1',
              'phase': 'Phase 4D.3',
              'buildId': 'test-build',
            },
          );
      final info = await BuildInformation.load();
      expect(info?.version, '1.0.0');
      expect(info?.buildNumber, '1');
      expect(info?.phase, 'Phase 4D.3');
      expect(info?.buildId, 'test-build');
      expect(info?.scoringPolicy, 'phase4b3.p1-proportional-v2');
      expect(info?.fillerScoringPolicy, 'phase4c.filler-bounded-linear-v1');
      expect(info?.overallScoringPolicy, 'phase4d1.overall-weighted-v1');
    },
  );

  test('missing or malformed build information is unavailable', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => {'version': '1.0.0'});
    expect(await BuildInformation.load(), isNull);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(await BuildInformation.load(), isNull);
  });
}
