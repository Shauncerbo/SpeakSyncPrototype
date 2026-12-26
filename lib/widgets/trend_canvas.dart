import 'package:flutter/material.dart';

import '../services/topic_score_trends.dart';

/// Analytics can project the same saved attempts into new instances. Compare
/// the small displayed window, not the identity of its source list.
bool sameTrendWindow(List<TopicScorePoint> a, List<TopicScorePoint> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].attemptNumber != b[i].attemptNumber ||
        a[i].date != b[i].date ||
        a[i].score != b[i].score) {
      return false;
    }
  }
  return true;
}

/// Only the paint layer listens to frame ticks. Labels and inspection controls
/// always read the selected attempt's final measurements, even during entry.
class TrendCanvas extends StatefulWidget {
  const TrendCanvas({
    super.key,
    required this.plotKey,
    required this.selectedIndex,
    required this.painter,
    this.visible,
  });

  final Key plotKey;
  final int selectedIndex;
  final Set<TopicScoreMetric>? visible;
  final CustomPainter Function(TrendMotion) painter;

  @override
  State<TrendCanvas> createState() => _TrendCanvasState();
}

class _TrendCanvasState extends State<TrendCanvas>
    with TickerProviderStateMixin {
  late final TrendMotion _motion;
  bool _entered = false;
  bool _animate = false;

  @override
  void initState() {
    super.initState();
    _motion = TrendMotion._(this, widget.selectedIndex, widget.visible);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    final reduce = MediaQuery.disableAnimationsOf(context);
    _animate = active && !reduce;
    // MainShell eagerly builds both tabs. Wait for the first enabled frame;
    // once shown, even a tab change midway through entry finishes the reveal.
    if (reduce || (!active && _entered)) {
      _entered = true;
      _motion._finish(widget.visible);
    } else if (active && !_entered) {
      _entered = true;
      _motion._entry.forward();
    }
  }

  @override
  void didUpdateWidget(TrendCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion._update(widget.selectedIndex, widget.visible, _animate);
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    // Isolate only the changing plot, not cards, legends or the dashboard.
    child: CustomPaint(key: widget.plotKey, painter: widget.painter(_motion)),
  );

  @override
  void dispose() {
    _motion._dispose();
    super.dispose();
  }
}

/// Owned by one mounted plot, never shared across topics or user accounts.
class TrendMotion {
  TrendMotion._(
    TickerProvider vsync,
    this._selected,
    Set<TopicScoreMetric>? visible,
  ) : _entry = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 500),
      ),
      _focus = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 180),
        value: 1,
      ),
      _lines = {
        if (visible != null)
          for (final metric in TopicScoreMetric.values)
            metric: AnimationController(
              vsync: vsync,
              duration: const Duration(milliseconds: 200),
              value: visible.contains(metric) ? 1 : 0,
            ),
      } {
    _reveal = CurvedAnimation(parent: _entry, curve: Curves.easeOutCubic);
    _highlight = CurvedAnimation(parent: _focus, curve: Curves.easeOut);
    repaint = Listenable.merge([_reveal, _highlight, ..._lines.values]);
  }

  final AnimationController _entry;
  final AnimationController _focus;
  final Map<TopicScoreMetric, AnimationController> _lines;
  late final CurvedAnimation _reveal;
  late final CurvedAnimation _highlight;
  late final Listenable repaint;
  int _selected;
  int? _previous;

  double opacity(TopicScoreMetric metric) => _lines[metric]!.value;

  // Cross-fade only highlights at real columns, never travel through a gap
  // or fabricate a measurement between two saved scores.
  double emphasis(int index) {
    if (index == _selected) return .45 + .55 * _highlight.value;
    if (index == _previous) return .55 * (1 - _highlight.value);
    return 0;
  }

  void _finish(Set<TopicScoreMetric>? visible) {
    if (!_entry.isCompleted) _entry.value = 1;
    if (!_focus.isCompleted) _focus.value = 1;
    _update(_selected, visible, false);
  }

  void _update(int selected, Set<TopicScoreMetric>? visible, bool animate) {
    if (selected != _selected) {
      _previous = _selected;
      _selected = selected;
      if (animate) {
        _focus.forward(from: 0);
      } else {
        _focus.value = 1;
      }
    }
    for (final entry in _lines.entries) {
      final line = entry.value;
      final show = visible!.contains(entry.key);
      if (!animate) {
        final target = show ? 1.0 : 0.0;
        if (line.isAnimating || line.value != target) line.value = target;
      } else if (show &&
          line.status != AnimationStatus.forward &&
          !line.isCompleted) {
        line.forward();
      } else if (!show &&
          line.status != AnimationStatus.reverse &&
          !line.isDismissed) {
        line.reverse();
      }
    }
  }

  void paintReveal(Canvas canvas, Size size, VoidCallback paint) {
    final fraction = _reveal.value;
    if (fraction == 1) {
      paint();
      return;
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * fraction, size.height));
    paint();
    canvas.restore();
  }

  void _dispose() {
    _reveal.dispose();
    _highlight.dispose();
    _entry.dispose();
    _focus.dispose();
    for (final line in _lines.values) {
      line.dispose();
    }
  }
}
