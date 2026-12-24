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
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(widthClass.cardPadding),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: context.colors.line),
        borderRadius: BorderRadius.circular(12),
      ),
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
