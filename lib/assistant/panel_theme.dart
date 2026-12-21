import 'package:flutter/material.dart';

/// Colours of Noxo's panel (brown plumage, amber eyes).
const kPanelBackground = Color(0xFF2B211A);
const kPanelCard = Color(0xFF3A2D23);
const kPanelText = Color(0xFFF5E9D3);
const kPanelMuted = Color(0xFFBFAE95);
const kPanelAccent = Color(0xFFF2B53A);
const kPanelDanger = Color(0xFFFF8F8F);

/// A titled card of the panel.
class PanelSection extends StatelessWidget {
  const PanelSection({super.key, required this.title, required this.children, this.trailing});

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(color: kPanelCard, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    style: const TextStyle(
                      color: kPanelAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// A small text button in the panel's accent colour.
class PanelButton extends StatelessWidget {
  const PanelButton({super.key, required this.label, required this.onTap, this.color});

  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color ?? kPanelAccent,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label),
    );
  }
}
