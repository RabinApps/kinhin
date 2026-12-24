import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import '../theme/width_class.dart';

/// A titled card. Pages are made of these.
class AppCard extends StatelessWidget {
  /// Creates a card.
  const AppCard({
    super.key,
    required this.widthClass,
    required this.title,
    this.subtitle,
    this.leading,
    this.badges = const [],
    this.trailing,
    this.children = const [],
  });

  /// The window's class, for the padding.
  final WidthClass widthClass;

  /// The title.
  final String title;

  /// A line under the title.
  final String? subtitle;

  /// Before the title: a tile.
  final Widget? leading;

  /// Under the title, for a card that has no room for them beside it.
  final List<Widget> badges;

  /// After the title.
  final Widget? trailing;

  /// The body, from top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PlainCard(
      widthClass: widthClass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Semantics(header: true, child: Text(title, style: text.titleMedium)),
                    if (badges.isNotEmpty) Wrap(spacing: 6, runSpacing: 4, children: badges),
                    if (subtitle case final subtitle?) Text(subtitle, style: text.bodySmall),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          ...children,
        ],
      ),
    );
  }
}

/// The box of a card without a title.
class PlainCard extends StatelessWidget {
  /// Creates the box around [child].
  const PlainCard({super.key, required this.widthClass, required this.child});

  /// The window's class, for the padding.
  final WidthClass widthClass;

  /// What is in it.
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      // The light of a control under the pointer or the keyboard is drawn on this, and would be hidden behind a box.
      Material(
        color: context.colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: context.colors.line),
        ),
        child: Container(width: double.infinity, padding: EdgeInsets.all(widthClass.cardPadding + 1), child: child),
      );
}
