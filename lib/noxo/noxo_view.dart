import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../win/win_desktop.dart';
import 'brain.dart';
import 'news_menu.dart';
import 'owl_painter.dart';
import 'pose.dart';

/// Size of Noxo's window and where his feet sit inside it (logical pixels).
const kNoxoWindowSize = NoxoGeometry.windowSize;
const kNoxoFeet = NoxoGeometry.windowFeet;

/// Space between Noxo's feet and his news menu, and around the menu (logical px).
const _menuGap = 50.0;
const _menuMargin = 4.0;

/// Noxo's window while his news menu is shown: the menu is beside him.
final _menuWindowSize =
    Size(kNoxoFeet.dx + _menuGap + kNewsMenuWidth + _menuMargin, kNoxoWindowSize.height);

/// Which side of Noxo the news menu is on.
enum _MenuSide { left, right }

/// Runs Noxo's brain, moves his window and draws him: every frame while he
/// moves, a few times a second when he is calm ([NoxoBrain.frameRate]).
class NoxoView extends StatefulWidget {
  const NoxoView({
    super.key,
    required this.brain,
    required this.desktop,
    required this.onMouseOver,
    required this.onDoubleClick,
    required this.onCall,
    required this.onToggleNest,
    required this.onNestMoved,
    this.news = const [],
  });

  final NoxoBrain brain;
  final WinDesktop desktop;

  /// Called when the cursor enters (true) or leaves (false) Noxo's body, so
  /// the window only catches clicks on Noxo and lets the rest through.
  final ValueChanged<bool> onMouseOver;

  /// Called when Noxo is double-clicked (opens the "Aujourd'hui" panel).
  final VoidCallback onDoubleClick;

  /// A click on the island: the owl is called, the chat opens.
  final VoidCallback onCall;

  /// Right click on Noxo: sends him to his nest, or brings him out.
  final VoidCallback onToggleNest;

  /// The nest was dragged to a new place.
  final VoidCallback onNestMoved;

  /// What Noxo has to tell you: shown in a menu beside him while he is
  /// perched. Empty when he has nothing to say.
  final List<NewsItem> news;

  @override
  State<NoxoView> createState() => _NoxoViewState();
}

class _NoxoViewState extends State<NoxoView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Timer? _timer;
  final _clock = Stopwatch()..start();
  Duration _last = Duration.zero;
  int _lastX = -1 << 30;
  int _lastY = -1 << 30;
  // Start as "over" so the first frame turns click-through on.
  bool _over = true;
  DateTime? _lastDown;

  /// Where the news menu is shown, or null when it is hidden.
  _MenuSide? _side;
  final _menuKey = GlobalKey();

  Size get _windowSize => _side == null ? kNoxoWindowSize : _menuWindowSize;

  /// Where Noxo's feet are inside his window: the menu is on the other side.
  Offset get _feet => _side == _MenuSide.left
      ? Offset(_menuWindowSize.width - kNoxoFeet.dx, kNoxoFeet.dy)
      : kNoxoFeet;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _step());
    _schedule();
  }

  /// Ticker (every frame) for a smooth Noxo, timer when he can go slower.
  void _schedule() {
    final fps = widget.brain.frameRate;
    if (fps >= 60) {
      _timer?.cancel();
      _timer = null;
      if (!_ticker.isActive) _ticker.start();
      return;
    }
    if (_ticker.isActive) _ticker.stop();
    _timer?.cancel();
    _timer = Timer(Duration(microseconds: (1e6 / fps).round()), _step);
  }

  void _step() {
    if (!mounted) return;
    final elapsed = _clock.elapsed;
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final brain = widget.brain;
    final desktop = widget.desktop;

    brain.scale = desktop.scale();
    brain.update(dt, desktop);

    final s = brain.scale;
    final side = _menuSide(s);
    final resized = side != _side;
    if (resized) setState(() => _side = side);
    final x = (brain.pos.dx - _feet.dx * s).round();
    final y = (brain.pos.dy - _feet.dy * s).round();
    if (resized) {
      _lastX = x;
      _lastY = y;
      final size = _windowSize;
      desktop.setWindowBounds(x, y, (size.width * s).round(), (size.height * s).round());
    } else if (x != _lastX || y != _lastY) {
      _lastX = x;
      _lastY = y;
      desktop.moveWindow(x, y);
    }
    desktop.showFeather(brain.hidden ? null : brain.featherPos, brain.featherOpacity);

    final cursor = desktop.cursor();
    final over = brain.state == NoxoState.dragged ||
        brain.hitTest(cursor) ||
        _menuRect(s).contains(cursor);
    if (over != _over) {
      _over = over;
      widget.onMouseOver(over);
    }

    if (brain.takeCall()) widget.onCall();
    if (brain.takeNestMoved()) widget.onNestMoved();

    brain.pose.changed();
    _schedule();
  }

  /// The side the news menu goes on, or null when it must not be shown.
  /// It stays on its side while shown, and goes where there is room.
  _MenuSide? _menuSide(double s) {
    if (widget.news.isEmpty || !widget.brain.canShowMenu) return null;
    if (_side != null) return _side;
    final work = widget.desktop.workArea(widget.brain.pos);
    final need = (_menuWindowSize.width - kNoxoFeet.dx) * s;
    return widget.brain.pos.dx + need <= work.right ? _MenuSide.right : _MenuSide.left;
  }

  /// The news menu on screen (physical px), or an empty rect.
  Rect _menuRect(double s) {
    final box = _menuKey.currentContext?.findRenderObject();
    if (_side == null || box is! RenderBox || !box.hasSize) return Rect.zero;
    final at = box.localToGlobal(Offset.zero);
    return Rect.fromLTWH(_lastX + at.dx * s, _lastY + at.dy * s, box.size.width * s,
        box.size.height * s);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side = _side;
    return Stack(
      children: [
        Positioned.fill(child: _owl()),
        if (side != null && widget.news.isNotEmpty)
          Positioned(
            left: side == _MenuSide.right ? kNoxoFeet.dx + _menuGap : _menuMargin,
            bottom: 8,
            // Clicks on the menu never reach Noxo (no drag, no double click).
            child: Listener(
              behavior: HitTestBehavior.opaque,
              // Pops open from Noxo's side.
              child: PopIn(
                alignment:
                    side == _MenuSide.right ? Alignment.bottomLeft : Alignment.bottomRight,
                child: NewsMenu(key: _menuKey, items: widget.news),
              ),
            ),
          ),
      ],
    );
  }

  Widget _owl() {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        final brain = widget.brain;
        // Right click: into the nest (island) or out of it.
        if (event.buttons & kSecondaryMouseButton != 0) {
          widget.onToggleNest();
          return;
        }
        if (brain.state == NoxoState.docked) {
          // In the island a single click calls Noxo: it opens the assistant.
          brain.press(widget.desktop.cursor());
          return;
        }
        final now = DateTime.now();
        final last = _lastDown;
        if (last != null && now.difference(last) < const Duration(milliseconds: 450)) {
          _lastDown = null;
          widget.onDoubleClick();
          return;
        }
        _lastDown = now;
        widget.brain.startDrag(widget.desktop.cursor());
      },
      child: CustomPaint(
        size: _windowSize,
        painter: OwlPainter(pose: widget.brain.pose, feet: _feet, windowSize: _windowSize),
      ),
    );
  }
}

/// Height of the strip above the "Aujourd'hui" panel where Noxo sits.
const kPanelPerchHeight = 118.0;

/// The "Aujourd'hui" panel opening: it unrolls upward while Noxo flies from
/// where he was ([start], his feet in this window, logical px) to the top of
/// it, then sits there, breathing and blinking at a slow pace. When
/// [closing], the other way round: the panel rolls down while he flies back
/// to [start], then [onClosed] is called.
class PanelWithNoxo extends StatefulWidget {
  const PanelWithNoxo({
    super.key,
    required this.start,
    required this.panel,
    this.closing = false,
    this.onClosed,
  });

  final Offset start;
  final Widget panel;
  final bool closing;
  final VoidCallback? onClosed;

  @override
  State<PanelWithNoxo> createState() => _PanelWithNoxoState();
}

class _PanelWithNoxoState extends State<PanelWithNoxo> with SingleTickerProviderStateMixin {
  static const _flight = Duration(milliseconds: 850);

  final _pose = NoxoPose();
  final _clock = Stopwatch();
  late final AnimationController _open;
  Timer? _idle;

  @override
  void initState() {
    super.initState();
    _open = AnimationController(vsync: this, duration: _flight)
      ..addListener(() => setState(_fly));
    // Lets the window take its new size before the flight starts.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _clock.start();
      _open.forward().whenComplete(_sit);
    });
    _fly();
  }

  /// Flapping toward the perch, wings folding at the landing.
  void _fly() {
    final t = _open.value;
    final k = Curves.easeInOut.transform(t);
    final landing = ((t - 0.85) / 0.15).clamp(0.0, 1.0);
    final time = _clock.elapsedMilliseconds / 1000;
    _pose
      ..time = time
      ..eyeOpen = 1
      ..look = Offset(0, -0.6 * (1 - landing) + 0.5 * landing)
      ..wingSpread = 0.9 * (1 - landing)
      ..wingFlap = math.sin(time * 22) * 0.55 * (1 - landing)
      ..feetTucked = landing < 0.5
      ..changed();
    _lean = math.sin(k * math.pi);
  }

  /// 0 → 1 → 0 along the flight: how much he leans into it.
  double _lean = 0;

  @override
  void didUpdateWidget(PanelWithNoxo old) {
    super.didUpdateWidget(old);
    if (widget.closing && !old.closing) {
      _idle?.cancel();
      _idle = null;
      if (!_clock.isRunning) _clock.start();
      _open.reverse().whenComplete(() {
        if (mounted) widget.onClosed?.call();
      });
    }
  }

  void _sit() {
    if (!mounted || widget.closing) return;
    _idle = Timer.periodic(const Duration(milliseconds: 80), (_) {
      final time = _clock.elapsedMilliseconds / 1000;
      _pose
        ..time = time
        ..wingSpread = 0
        ..wingFlap = 0
        ..feetTucked = false
        ..tilt = 0
        // A short blink every 4 seconds.
        ..eyeOpen = time % 4 > 3.85 ? 0.05 : 1
        // He looks down at the panel.
        ..look = const Offset(0, 0.5)
        ..changed();
    });
  }

  /// Noxo's feet along the flight: a gentle arc from [start] to the perch.
  Offset _feet(Size size) {
    final k = Curves.easeInOut.transform(_open.value);
    final end = Offset(size.width / 2, kPanelPerchHeight);
    final at = Offset.lerp(widget.start, end, k)!;
    return at + Offset(0, -30 * math.sin(k * math.pi));
  }

  @override
  void dispose() {
    _idle?.cancel();
    _open.dispose();
    _pose.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _open.value;
    // The panel unrolls just behind him, and is all there when he lands.
    final reveal = Curves.easeOut.transform((t / 0.9).clamp(0.0, 1.0));
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      // Leans a little sideways when he comes from aside.
      if (_open.isAnimating) {
        _pose.tilt = (size.width / 2 - widget.start.dx).sign * 0.15 * _lean;
      }
      return Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Opacity(
              opacity: (t * 3).clamp(0.0, 1.0),
              child: ClipRect(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  heightFactor: reveal,
                  child: SizedBox(
                    height: math.max(0, size.height - kPanelPerchHeight),
                    child: IgnorePointer(ignoring: widget.closing, child: widget.panel),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: OwlPainter(pose: _pose, feet: _feet(size), windowSize: size),
              ),
            ),
          ),
        ],
      );
    });
  }
}
