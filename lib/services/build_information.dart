import 'package:flutter/services.dart';

import 'performance_scoring.dart';

/// Android's values are embedded in the APK by Gradle, not read from the
/// developer's current checkout. Unavailable platforms are never guessed.
class BuildInformation {
  const BuildInformation({
    required this.version,
    required this.buildNumber,
    required this.phase,
    required this.buildId,
  });

  final String version;
  final String buildNumber;
  final String phase;
  final String buildId;
  String get scoringPolicy => const PerformanceScoringPolicy().id;
  String get fillerScoringPolicy => PerformanceScoringPolicy.fillerId;
  String get overallScoringPolicy => PerformanceScoringPolicy.overallId;

  static const _channel = MethodChannel(
    'com.speaksync.speaksync_prototype/build_info',
  );

  static Future<BuildInformation?> load() async {
    try {
      final data = await _channel.invokeMapMethod<String, dynamic>(
        'getBuildInfo',
      );
      if (data == null ||
          ['version', 'buildNumber', 'phase', 'buildId'].any(
            (key) => data[key] is! String || (data[key] as String).isEmpty,
          )) {
        return null;
      }
      return BuildInformation(
        version: data['version'] as String,
        buildNumber: data['buildNumber'] as String,
        phase: data['phase'] as String,
        buildId: data['buildId'] as String,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
