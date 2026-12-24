import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import 'basics.dart';
import 'selectable.dart';
import 'words.dart';

/// A row in a card: a mark, a name with a badge, lines below, and what can be done with it. The [value] and the
/// [buttons] are beside the text where the row has the room, and under it where it has not. The text can be selected,
/// except in a row that a click opens.
class AppRow extends StatelessWidget {
  /// Creates a row.
  const AppRow({
    super.key,
    required this.title,
    this.lines = const [],
    this.leading,
    this.place,
    this.badge,
    this.warning,
    this.error,
    this.value,
    this.trailing,
    this.buttons = const [],
    this.highlighted = false,
    this.muted = false,
    this.onTap,
    this.onClick,
  });

  /// The narrowest row that keeps its value and buttons beside the text, at the normal text size.
  static const _roomBeside = 400.0;

  /// The narrowest row that keeps a badge at its end, at the normal text size.
  static const _roomForBadge = 240.0;

  /// Before the text: a tile or a dot.
  final Widget? leading;

  /// The name.
  final String title;

  /// Before the name, small: its number in a line.
  final String? place;

  /// After the name.
  final Widget? badge;

  /// The details, one line each. Empty ones are left out.
  final List<String> lines;

  /// What the user should look at, in the warning colour.
  final String? warning;

  /// What is wrong with it, in the error colour.
  final String? error;

  /// A short answer to the name, such as "installed".
  final String? value;

  /// Always beside the text: a switch or a badge.
  final Widget? trailing;

  /// What can be done with it.
  final List<Widget> buttons;

  /// Whether it stands out from the rows around it.
  final bool highlighted;

  /// Whether its name is grey, because what it switches cannot be changed now.
  final bool muted;

  /// Opens it.
  final VoidCallback? onTap;

  /// Does with a click anywhere on the row what one of its [buttons] does. The keyboard and a screen reader use the
  /// button, so they do not meet the same thing twice.
  final VoidCallback? onClick;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final actions = NotSelectable(child: Wrap(spacing: 8, runSpacing: 6, children: buttons));
    Widget selectable(Widget words) => (onTap ?? onClick) == null ? Selectable(child: words) : words;
    final row = RowBox(
      highlighted: highlighted,
      onTap: onTap ?? onClick,
      pointerOnly: onTap == null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaler = MediaQuery.textScalerOf(context);
          final beside = constraints.maxWidth >= scaler.scale(_roomBeside);
          // A badge grows with the text and would squeeze the name; a switch does not.
          final badgeUnder = trailing is AppBadge && constraints.maxWidth < scaler.scale(_roomForBadge);
          final answer = value == null
              ? null
              : Words(
                  value!,
                  style: text.bodyMedium!.copyWith(color: context.colors.textMuted),
                  // Two lines of it end at the row's end too.
                  textAlign: beside ? TextAlign.end : null,
                );
          final oneLine =
              (warning ?? error) == null &&
              lines.every((line) => line.isEmpty) &&
              (beside || (answer ?? buttons.firstOrNull) == null);
          return Row(
            spacing: 10,
            crossAxisAlignment: oneLine ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            children: [
              ?leading,
              Expanded(
                flex: 3,
                child: selectable(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (place case final place?)
                            Text(
                              place,
                              style: text.bodySmall!.copyWith(color: highlighted ? context.colors.accentText : null),
                            ),
                          Text(title, style: text.labelLarge!.copyWith(color: muted ? context.colors.textMuted : null)),
                          if (badge case final badge?) NotSelectable(child: badge),
                          if (badgeUnder) NotSelectable(child: trailing!),
                        ],
                      ),
                      for (final line in lines)
                        if (line.isNotEmpty) Words(line, style: text.bodySmall),
                      if (!beside) ?answer,
                      if (warning case final warning?)
                        Words(warning, style: text.bodySmall!.copyWith(color: context.colors.warn)),
                      if (error case final error?)
                        Words(error, style: text.bodySmall!.copyWith(color: context.colors.error)),
                      if (!beside && buttons.isNotEmpty)
                        Padding(padding: const EdgeInsets.only(top: 4), child: actions),
                    ],
                  ),
                ),
              ),
              if (beside && answer != null)
                Flexible(
                  flex: 2,
                  child: Align(alignment: AlignmentDirectional.centerEnd, heightFactor: 1, child: selectable(answer)),
                ),
              if (!badgeUnder) ?trailing,
              if (beside && buttons.isNotEmpty) actions,
            ],
          );
        },
      ),
    );
    return onTap == null ? row : Semantics(button: true, child: row);
  }
}
