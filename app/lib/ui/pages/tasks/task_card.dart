import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../sheets/edit_config_sheet.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';

/// A card with a button: beside the title where it has the room, and under it where it has not.
class ActionCard extends StatelessWidget {
  /// Creates the card.
  const ActionCard({
    super.key,
    required this.widthClass,
    required this.title,
    this.subtitle,
    required this.action,
    required this.children,
  });

  /// The narrowest card with its button beside the title.
  static const _roomBeside = 520.0;

  /// The window's class.
  final WidthClass widthClass;

  /// The title.
  final String title;

  /// A line under the title.
  final String? subtitle;

  /// The button.
  final Widget action;

  /// The body, from top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final beside = constraints.maxWidth >= _roomBeside;
      return AppCard(
        widthClass: widthClass,
        title: title,
        subtitle: subtitle,
        trailing: beside ? action : null,
        children: [
          if (!beside) Padding(padding: const EdgeInsets.only(top: 8), child: action),
          ...children,
        ],
      );
    },
  );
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
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(widthClass.cardPadding),
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border.all(color: context.colors.line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

/// Opens the YAML editor, where tasks are written for a daemon that cannot save them for the app.
class EditTasksButton extends StatelessWidget {
  /// Creates the button.
  const EditTasksButton({super.key, this.kind = ButtonKind.plain, this.small = false});

  /// How much it stands out.
  final ButtonKind kind;

  /// Whether it is in a card.
  final bool small;

  @override
  Widget build(BuildContext context) =>
      AppButton(context.t.runtimesPage.editYaml, kind: kind, small: small, onPressed: () => showEditConfig(context));
}

/// The name of a column over a table.
class ColumnName extends StatelessWidget {
  /// Creates the name.
  const ColumnName(this.name, {super.key});

  /// The name.
  final String name;

  @override
  Widget build(BuildContext context) => Text(
    name.toUpperCase(),
    style: Theme.of(context).textTheme.labelMedium!.copyWith(color: context.colors.textMuted),
  );
}
