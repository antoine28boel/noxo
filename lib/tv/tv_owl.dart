import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../noxo/owl_painter.dart';
import '../noxo/pose.dart';

/// What the home screen wants from Noxo: where to look, whether he sleeps
/// or is pleased.
class OwlMood {
  /// Where he looks, each axis in -1..1.
  Offset look = Offset.zero;
  bool sleeping = false;
  bool happy = false;
  Timer? _happyTimer;

  /// Noxo is pleased for a moment (an action went well).
  void cheer() {
    happy = true;
    _happyTimer?.cancel();
    _happyTimer = Timer(const Duration(milliseconds: 1600), () => happy = false);
  }

  void dispose() => _happyTimer?.cancel();
}

/// Noxo on the TV: breathes, blinks, follows the focused tile with his eyes,
/// dozes off when the remote is left alone.
class TvOwl extends StatefulWidget {
  const TvOwl({super.key, required this.mood});

  final OwlMood mood;

  @override
  State<TvOwl> createState() => _TvOwlState();
}

class _TvOwlState extends State<TvOwl> with SingleTickerProviderStateMixin {
  final _pose = NoxoPose();
  final _random = math.Random();
  late final _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _nextBlink = 2;
  double _blinkUntil = -1;
  Offset _look = Offset.zero;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final t = elapsed.inMicroseconds / 1e6;
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = elapsed;
    final mood = widget.mood;

    _pose.time = t;
    _pose.sleeping = mood.sleeping;
    _pose.happy = mood.happy && !mood.sleeping;

    if (t >= _nextBlink) {
      _blinkUntil = t + 0.14;
      _nextBlink = t + 2.5 + _random.nextDouble() * 4;
    }
    _pose.eyeOpen = t < _blinkUntil ? 0.0 : 1.0;

    // The eyes, then the head, follow the focused tile smoothly.
    final k = 1 - math.exp(-dt * 6);
    _look = Offset.lerp(_look, mood.sleeping ? Offset.zero : mood.look, k)!;
    _pose.look = _look;
    _pose.headTurn = _look.dx * 0.6;
    _pose.tilt = mood.sleeping ? 0.08 : _look.dx * 0.05;
    _pose.changed();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      // The sketch spans about 330 units from the "z" of his sleep to his feet.
      final scale = size.height / 330;
      return CustomPaint(
        size: size,
        painter: OwlPainter(
          pose: _pose,
          feet: Offset(size.width / 2, size.height - 4 * scale),
          owlScale: scale,
          windowSize: size,
        ),
      );
    });
  }
}
