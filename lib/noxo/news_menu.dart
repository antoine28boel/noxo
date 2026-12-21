import 'package:flutter/material.dart';

const _background = Color(0xFF2B211A);
const _text = Color(0xFFF5E9D3);
const _muted = Color(0xFFBFAE95);
const _accent = Color(0xFFF2B53A);

/// Width of the menu Noxo shows beside him (logical px).
const kNewsMenuWidth = 180.0;

/// One thing Noxo has to tell you, with the answers you can give.
class NewsItem {
  const NewsItem({required this.title, this.detail, this.actions = const []});

  final String title;
  final String? detail;
  final List<NewsAction> actions;
}

class NewsAction {
  const NewsAction(this.label, this.onPressed, {this.primary = false});

  final String label;
  final VoidCallback onPressed;
  final bool primary;
}

/// The little menu Noxo shows beside him when he has something to say.
class NewsMenu extends StatelessWidget {
  const NewsMenu({super.key, required this.items});

  final List<NewsItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: kNewsMenuWidth,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: _background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _accent.withValues(alpha: 0.6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 14, color: Color(0x33F5E9D3)),
            ..._item(items[i]),
          ],
        ],
      ),
    );
  }

  List<Widget> _item(NewsItem item) => [
        Text(item.title,
            style: const TextStyle(color: _text, fontSize: 12.5, fontWeight: FontWeight.w600)),
        if (item.detail != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(item.detail!, style: const TextStyle(color: _muted, fontSize: 11)),
          ),
        if (item.actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              runSpacing: 4,
              children: [for (final a in item.actions) _button(a)],
            ),
          ),
      ];

  Widget _button(NewsAction action) {
    final style = ButtonStyle(
      visualDensity: VisualDensity.compact,
      minimumSize: const WidgetStatePropertyAll(Size(0, 28)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 12)),
    );
    return action.primary
        ? FilledButton(
            onPressed: action.onPressed,
            style: style.copyWith(
              backgroundColor: const WidgetStatePropertyAll(_accent),
              foregroundColor: const WidgetStatePropertyAll(_background),
            ),
            child: Text(action.label),
          )
        : TextButton(
            onPressed: action.onPressed,
            style: style.copyWith(foregroundColor: const WidgetStatePropertyAll(_muted)),
            child: Text(action.label),
          );
  }
}

/// Makes [child] pop open from [alignment]: it grows and fades in.
class PopIn extends StatelessWidget {
  const PopIn({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
    this.duration = const Duration(milliseconds: 220),
  });

  final Widget child;
  final Alignment alignment;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutBack,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.6 + 0.4 * t, alignment: alignment, child: child),
      ),
    );
  }
}
