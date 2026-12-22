import 'dart:math' as math;

class PosturePerformanceConfig {
  const PosturePerformanceConfig({
    this.analysisInterval = const Duration(milliseconds: 300),
    this.maximumInferenceDimension = 320,
  });

  /// Posture is deliberately lower priority than preview/audio smoothness.
  /// 300 ms means at most about 3.3 pose requests per second. The frame gate
  /// still allows only one request at a time and drops frames while native
  /// inference is busy, so slower devices cannot build up a stale queue.
  final Duration analysisInterval;

  /// YUV is converted directly into this aspect-ratio-preserving bound. This
  /// affects only MediaPipe input; the visible camera preview stays high-res.
  final int maximumInferenceDimension;
}

class PoseFrameGate {
  PoseFrameGate({required this.minimumInterval});

  final Duration minimumInterval;
  Duration? _lastAcceptedAt;
  bool _busy = false;
  int _skippedFrames = 0;

  bool get isBusy => _busy;
  int get skippedFrames => _skippedFrames;

  bool tryAcquire(Duration timestamp) {
    if (_busy) {
      _skippedFrames++;
      return false;
    }
    final previous = _lastAcceptedAt;
    if (previous != null && timestamp - previous < minimumInterval) {
      _skippedFrames++;
      return false;
    }
    _busy = true;
    _lastAcceptedAt = timestamp;
    return true;
  }

  void complete() => _busy = false;

  void reset() {
    _lastAcceptedAt = null;
    _busy = false;
    _skippedFrames = 0;
  }
}

class PosePerformanceDiagnostics {
  final Stopwatch _window = Stopwatch();
  int _processedFrames = 0;
  double _totalProcessingMilliseconds = 0;
  double _totalConversionMilliseconds = 0;
  double _totalInferenceMilliseconds = 0;

  int get processedFrames => _processedFrames;

  double get averageProcessingMilliseconds => _processedFrames == 0
      ? 0
      : _totalProcessingMilliseconds / _processedFrames;

  double get averageConversionMilliseconds => _processedFrames == 0
      ? 0
      : _totalConversionMilliseconds / _processedFrames;

  double get averageInferenceMilliseconds => _processedFrames == 0
      ? 0
      : _totalInferenceMilliseconds / _processedFrames;

  double get processedFramesPerSecond {
    final seconds =
        _window.elapsedMicroseconds / Duration.microsecondsPerSecond;
    return seconds <= 0 ? 0 : _processedFrames / seconds;
  }

  void start() {
    if (!_window.isRunning) _window.start();
  }

  void recordProcessed({
    required Duration processingDuration,
    required Duration conversionDuration,
    required Duration inferenceDuration,
  }) {
    start();
    _processedFrames++;
    _totalProcessingMilliseconds += processingDuration.inMicroseconds / 1000;
    _totalConversionMilliseconds += conversionDuration.inMicroseconds / 1000;
    _totalInferenceMilliseconds += inferenceDuration.inMicroseconds / 1000;
  }

  String summary({required int skippedFrames}) {
    final inferenceAverage = averageInferenceMilliseconds.round();
    final conversionAverage = averageConversionMilliseconds.round();
    final fps = processedFramesPerSecond.toStringAsFixed(1);
    return 'Pose: inference avg ${inferenceAverage}ms, '
        'conversion avg ${conversionAverage}ms, processed $fps FPS, '
        'skipped frames $skippedFrames';
  }

  void reset() {
    _window
      ..stop()
      ..reset();
    _processedFrames = 0;
    _totalProcessingMilliseconds = 0;
    _totalConversionMilliseconds = 0;
    _totalInferenceMilliseconds = 0;
  }
}

int boundedInferenceDimension(int requested) =>
    math.max(128, math.min(640, requested));

/// Compare camera acquisition to response delivery using the same monotonic
/// rehearsal clock. No extension of the existing measurement gap thresholds.
bool isFreshVisualSample({
  required Duration capturedAt,
  required Duration receivedAt,
  required Duration maximumAge,
}) {
  final age = receivedAt - capturedAt;
  return age >= Duration.zero && age <= maximumAge;
}

enum VisualSampleQuality {
  valid,
  missing,
  invalidLandmarks,
  stale,
  nativeError,
}

/// Counts only events, not student images or coordinates. Used to distinguish
/// visibility losses from transport/inference delays in private device logs.
class VisualCoverageDiagnostics {
  final Map<VisualSampleQuality, int> _pose = {};
  final Map<VisualSampleQuality, int> _face = {};
  int nativeBusy = 0;
  int transportFailures = 0;
  int _poseFrames = 0;
  int _faceFrames = 0;
  int _poseMicros = 0;
  int _faceMicros = 0;

  void recordPose(VisualSampleQuality quality) =>
      _pose.update(quality, (v) => v + 1, ifAbsent: () => 1);
  void recordFace(VisualSampleQuality quality) =>
      _face.update(quality, (v) => v + 1, ifAbsent: () => 1);
  int poseCount(VisualSampleQuality quality) => _pose[quality] ?? 0;
  int faceCount(VisualSampleQuality quality) => _face[quality] ?? 0;
  void recordTiming(
    Duration pose,
    Duration face, {
    bool poseRan = true,
    bool faceRan = true,
  }) {
    if (poseRan) {
      _poseFrames++;
      _poseMicros += pose.inMicroseconds;
    }
    if (faceRan) {
      _faceFrames++;
      _faceMicros += face.inMicroseconds;
    }
  }

  String summary() {
    String counts(Map<VisualSampleQuality, int> values) => VisualSampleQuality
        .values
        .map((q) => '${q.name}=${values[q] ?? 0}')
        .join(', ');
    String average(int micros, int frames) => frames == 0
        ? 'n/a'
        : '${(micros / frames / 1000).toStringAsFixed(1)}ms';
    return 'Pose [${counts(_pose)}]; Face [${counts(_face)}]; pose avg ${average(_poseMicros, _poseFrames)}; face avg ${average(_faceMicros, _faceFrames)}; native busy $nativeBusy; transport failures $transportFailures';
  }

  void reset() {
    _pose.clear();
    _face.clear();
    nativeBusy = 0;
    transportFailures = 0;
    _poseFrames = 0;
    _faceFrames = 0;
    _poseMicros = 0;
    _faceMicros = 0;
  }
}
