import 'package:flutter/material.dart';

import 'tv_theme.dart';

/// A tile of the TV home screen, driven with the remote: grows and glows
/// when focused, runs [onPressed] on OK.
class TvTileCard extends StatefulWidget {
  const TvTileCard({
    super.key,
    required this.label,
    required this.onPressed,
    this.subtitle,
    this.banner,
    this.iconImage,
    this.icon,
    this.dimmed = false,
    this.autofocus = false,
    this.onFocused,
  });

  final String label;
  final String? subtitle;
  final VoidCallback onPressed;

  /// A 16:9 picture filling the whole tile (an app's TV banner).
  final ImageProvider? banner;

  /// A square picture above the label (an app's icon).
  final ImageProvider? iconImage;
  final IconData? icon;

  /// Shown faded (an app that isn't installed).
  final bool dimmed;
  final bool autofocus;

  /// Where the tile is on screen once it gets the focus.
  final ValueChanged<Rect>? onFocused;

  static const width = 176.0;
  static const height = 99.0;

  @override
  State<TvTileCard> createState() => _TvTileCardState();
}

class _TvTileCardState extends State<TvTileCard> {
  bool _focused = false;

  void _focusChanged(bool focused) {
    setState(() => _focused = focused);
    if (!focused) return;
    Scrollable.ensureVisible(
      context,
      alignment: 0.5,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      widget.onFocused?.call(box.localToGlobal(Offset.zero) & box.size);
    }
  }

  Object? _activate(Intent intent) {
    widget.onPressed();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onFocusChange: _focusChanged,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: _activate),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: _activate),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _focused ? 1.08 : 1.0,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: TvTileCard.width,
            height: TvTileCard.height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: kTvCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _focused ? kTvAmber : Colors.transparent, width: 3),
              boxShadow: [
                if (_focused) BoxShadow(color: kTvAmber.withValues(alpha: 0.35), blurRadius: 18),
              ],
            ),
            child: Opacity(opacity: widget.dimmed ? 0.45 : 1.0, child: _content()),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final banner = widget.banner;
    if (banner != null) {
      return Image(image: banner, fit: BoxFit.cover, gaplessPlayback: true);
    }
    final iconImage = widget.iconImage;
    final icon = widget.icon;
    final subtitle = widget.subtitle;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (iconImage != null)
            Image(image: iconImage, width: 36, height: 36, gaplessPlayback: true)
          else if (icon != null)
            Icon(icon, size: 30, color: kTvAmber),
          const SizedBox(height: 6),
          Text(
            widget.label,
            maxLines: subtitle == null ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kTvCream),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.white60),
            ),
        ],
      ),
    );
  }
}
