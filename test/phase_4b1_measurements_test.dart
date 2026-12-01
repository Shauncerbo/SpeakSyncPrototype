import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/services/filler_analysis.dart';
import 'package:speaksync_prototype/services/performance_scoring.dart';
import 'package:speaksync_prototype/services/speaking_pace.dart';

void main() {
  test(
    '131-second final transcript uses same duration for pace and fillers',
    () {
      final transcript = [
        ...List.filled(108, 'speech'),
        ...List.filled(5, 'kuan'),
      ].join(' ');
      const duration = Duration(seconds: 131);
      final pace = SpeakingPace.fromTranscript(transcript, duration);
      final fillers = FillerAnalysis.fromTranscript(transcript, duration);
      expect(pace.totalWords, 113);
      expect(pace.wordsPerMinute, closeTo(51.75572519, 0.000001));
      expect(
        PerformanceScoring.proportionalPaceScore(pace.wordsPerMinute),
        closeTo(43.12977099, 0.000001),
      );
      expect(fillers.total, 5);
      expect(fillers.perMinute, closeTo(2.29007634, 0.000001));
    },
  );
}
