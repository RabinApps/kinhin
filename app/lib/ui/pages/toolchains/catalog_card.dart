import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/copy_button.dart';
import '../../components/fields.dart';
import '../../theme/width_class.dart';
import 'guide_card.dart';
import 'toolchains_text.dart';

/// What can be installed, by group, with something to copy for each entry.
class CatalogCard extends StatelessWidget {
  /// Creates the card.
  const CatalogCard(this.entries, {super.key, required this.widthClass, required this.group, required this.onGroup});

  /// Everything that can be installed.
  final List<ToolchainsCatalogEntry> entries;

  /// The window's class.
  final WidthClass widthClass;

  /// The group in view; null for the first one.
  final String? group;

  /// Chooses a group.
  final ValueChanged<String> onGroup;

  /// The group that is not the daemon's: whole examples.
  static const _examples = 'examples';

  @override
  Widget build(BuildContext context) {
    final t = context.t.toolchains.catalog;
    final options = {
      for (final entry in entries) entry.category: context.t.catalogGroup(entry.category),
      _examples: t.examples,
    };
    final shown = options.containsKey(group) ? group! : options.keys.first;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: widthClass == WidthClass.regular
              ? AppSegments(value: shown, options: options, onChanged: onGroup)
              : AppSelect(label: '', semanticLabel: t.group, value: shown, options: options, onChanged: onGroup),
        ),
        if (shown == 'stacks') Note(t.stacksNote),
        for (final entry in entries)
          if (entry.category == shown) _row(context, entry),
        if (shown == _examples) ...[
          Note(t.examplesNote),
          for (final example in context.t.catalogExamples())
            Padding(padding: const EdgeInsets.only(top: 12), child: ExampleView(example)),
          const SizedBox(height: 16),
          Text(t.bakeTitle, style: Theme.of(context).textTheme.labelLarge),
          Note(t.bake),
          Note(t.platforms),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, ToolchainsCatalogEntry entry) {
    final version = context.t.catalogVersion(entry);
    final regular = widthClass == WidthClass.regular;
    return AppRow(
      key: ValueKey(entry.id),
      title: entry.id,
      badge: regular ? null : AppBadge(version),
      value: regular ? version : null,
      lines: context.t.catalogLines(entry),
      buttons: [CopyButton(entry.spec, name: entry.id)],
    );
  }
}
