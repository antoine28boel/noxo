import 'dart:async';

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

    if (brain.takeCall()) widget.onDoubleClick();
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

/// Noxo sitting calmly on top of the "Aujourd'hui" panel: he breathes and
/// blinks, at a slow pace.
class PanelNoxo extends StatefulWidget {
  const PanelNoxo({super.key});

  @override
  State<PanelNoxo> createState() => _PanelNoxoState();
}

class _PanelNoxoState extends State<PanelNoxo> {
  final _pose = NoxoPose();
  final _clock = Stopwatch()..start();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      final t = _clock.elapsedMilliseconds / 1000;
      _pose
        ..time = t
        // A short blink every 4 seconds.
        ..eyeOpen = t % 4 > 3.85 ? 0.05 : 1
        // He looks down at the panel.
        ..look = const Offset(0, 0.5)
        ..changed();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _pose.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => CustomPaint(
        size: box.biggest,
        painter: OwlPainter(pose: _pose, feet: Offset(box.maxWidth / 2, box.maxHeight)),
      ),
    );
  }
}
