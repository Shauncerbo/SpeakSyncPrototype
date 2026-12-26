import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import 'common_widgets.dart';

/// Only the launch screen uses this loader. Other marks share the static logo.
class SplashWaveformLogo extends StatelessWidget {
  const SplashWaveformLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Starting SpeakSync',
    excludeSemantics: true,
    child: RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size * 606 / 684,
        child: MediaQuery.disableAnimationsOf(context)
            ? SpeakSyncLogo(size: size, showName: false, light: true)
            : const _Waveform(),
      ),
    ),
  );
}

class _Waveform extends StatefulWidget {
  const _Waveform();

  @override
  State<_Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<_Waveform>
    with SingleTickerProviderStateMixin {
  static const _step = Duration(milliseconds: 200);
  final _active = ValueNotifier<int>(0);
  late final AnimationController _clock;
  late final ImageStream _stream;
  late final ImageStreamListener _listener;
  ImageInfo? _frame;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: _step * 6)
      ..addListener(_tick)
      ..repeat();
    _listener = ImageStreamListener((frame, synchronous) {
      _frame?.dispose();
      _frame = frame;
      if (!synchronous && mounted) setState(() {});
    });
    _stream = const ExactAssetImage(
      'assets/branding/speaksync_symbol.png',
    ).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  void _tick() {
    // Notify the paint layer only at a step boundary, not on every frame.
    final elapsed = _clock.lastElapsedDuration ?? Duration.zero;
    _active.value = (elapsed.inMicroseconds ~/ _step.inMicroseconds) % 6;
  }

  @override
  void dispose() {
    _stream.removeListener(_listener);
    _frame?.dispose();
    _clock.dispose();
    _active.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: const Key('splash_waveform'),
    painter: _SymbolPainter(_frame?.image, _active),
  );
}

class _SymbolPainter extends CustomPainter {
  _SymbolPainter(this.symbol, this.active) : super(repaint: active);

  final ui.Image? symbol;
  final ValueNotifier<int> active;

  // Transparent gutters in the 684 x 606 source PNG. These only divide the
  // tint, never define the shapes: all edges and coverage come from the PNG.
  static const _cuts = [92, 169, 249, 333, 426, 513, 589];

  @override
  void paint(Canvas canvas, Size size) {
    final image = symbol;
    if (image == null || size.isEmpty) return;
    final bounds = Offset.zero & size;
    final sx = size.width / 684;
    final sy = size.height / 606;
    // Isolate srcATop from the navy backdrop. It preserves the PNG's alpha
    // including antialiased edges and leaves the outline untouched.
    canvas.saveLayer(bounds, Paint());
    canvas.drawImageRect(
      image,
      const Rect.fromLTWH(0, 0, 684, 606),
      bounds,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final tint = Paint()..blendMode = BlendMode.srcATop;
    for (var bar = 0; bar < 6; bar++) {
      tint.color = bar == active.value ? brightTeal : surface;
      canvas.drawRect(
        Rect.fromLTRB(_cuts[bar] * sx, 85 * sy, _cuts[bar + 1] * sx, 439 * sy),
        tint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SymbolPainter oldDelegate) =>
      symbol != oldDelegate.symbol || active != oldDelegate.active;
}
