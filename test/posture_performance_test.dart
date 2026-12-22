import 'package:flutter_test/flutter_test.dart';
import 'package:speaksync_prototype/services/posture_performance.dart';

void main() {
  test('capture freshness uses the unchanged gap with no padding', () {
    const captured = Duration(seconds: 1);
    const gap = Duration(milliseconds: 700);
    expect(
      isFreshVisualSample(
        capturedAt: captured,
        receivedAt: captured + gap,
        maximumAge: gap,
      ),
      isTrue,
    );
    expect(
      isFreshVisualSample(
        capturedAt: captured,
        receivedAt: captured + gap + const Duration(microseconds: 1),
        maximumAge: gap,
      ),
      isFalse,
    );
    expect(
      isFreshVisualSample(
        capturedAt: captured,
        receivedAt: Duration.zero,
        maximumAge: gap,
      ),
      isFalse,
    );
  });
  test(
    'coverage diagnostics distinguish missing landmarks from stale frames',
    () {
      final diagnostics = VisualCoverageDiagnostics();
      diagnostics.recordPose(VisualSampleQuality.valid);
      diagnostics.recordFace(VisualSampleQuality.missing);
      diagnostics.recordFace(VisualSampleQuality.stale);
      diagnostics.recordTiming(
        const Duration(milliseconds: 100),
        const Duration(milliseconds: 200),
      );
      expect(diagnostics.poseCount(VisualSampleQuality.valid), 1);
      expect(diagnostics.faceCount(VisualSampleQuality.missing), 1);
      expect(diagnostics.faceCount(VisualSampleQuality.stale), 1);
      expect(diagnostics.summary(), contains('face avg 200.0ms'));
      diagnostics.reset();
      expect(diagnostics.faceCount(VisualSampleQuality.stale), 0);
    },
  );
  test('pose gate targets about 3.3 FPS by default', () {
    const config = PosturePerformanceConfig();
    expect(config.analysisInterval, const Duration(milliseconds: 300));
    expect(config.maximumInferenceDimension, 320);

    final gate = PoseFrameGate(minimumInterval: config.analysisInterval);

    expect(gate.tryAcquire(Duration.zero), isTrue);
    gate.complete();
    expect(gate.tryAcquire(const Duration(milliseconds: 299)), isFalse);
    expect(gate.tryAcquire(const Duration(milliseconds: 300)), isTrue);
    gate.complete();
    expect(gate.skippedFrames, 1);
  });

  test('pose gate drops frames while inference is busy and never queues', () {
    final gate = PoseFrameGate(
      minimumInterval: const Duration(milliseconds: 500),
    );

    expect(gate.tryAcquire(Duration.zero), isTrue);
    expect(gate.tryAcquire(const Duration(seconds: 1)), isFalse);
    expect(gate.isBusy, isTrue);
    expect(gate.skippedFrames, 1);
    gate.complete();
    expect(gate.tryAcquire(const Duration(seconds: 1)), isTrue);
  });

  test('pose gate reset clears busy, throttle, and skipped state', () {
    final gate = PoseFrameGate(
      minimumInterval: const Duration(milliseconds: 500),
    );
    gate.tryAcquire(Duration.zero);
    gate.tryAcquire(const Duration(milliseconds: 10));

    gate.reset();

    expect(gate.isBusy, isFalse);
    expect(gate.skippedFrames, 0);
    expect(gate.tryAcquire(Duration.zero), isTrue);
  });

  test('inference dimension is constrained to a safe configurable range', () {
    expect(boundedInferenceDimension(64), 128);
    expect(boundedInferenceDimension(384), 384);
    expect(boundedInferenceDimension(1000), 640);
  });

  test('diagnostics calculates average time and a periodic summary', () {
    final diagnostics = PosePerformanceDiagnostics();
    diagnostics.recordProcessed(
      processingDuration: const Duration(milliseconds: 50),
      conversionDuration: const Duration(milliseconds: 10),
      inferenceDuration: const Duration(milliseconds: 40),
    );
    diagnostics.recordProcessed(
      processingDuration: const Duration(milliseconds: 70),
      conversionDuration: const Duration(milliseconds: 10),
      inferenceDuration: const Duration(milliseconds: 60),
    );

    expect(diagnostics.averageProcessingMilliseconds, 60);
    expect(diagnostics.averageConversionMilliseconds, 10);
    expect(diagnostics.averageInferenceMilliseconds, 50);
    expect(diagnostics.summary(skippedFrames: 4), contains('50ms'));
    expect(diagnostics.summary(skippedFrames: 4), contains('skipped frames 4'));
  });
}
