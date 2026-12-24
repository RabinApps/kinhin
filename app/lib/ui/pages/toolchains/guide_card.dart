import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../components/copy_button.dart';
import '../../components/link_text.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'toolchains_text.dart';

/// Explains where toolchains come from, with three examples to copy.
class GuideCard extends StatelessWidget {
  /// Creates the card.
  const GuideCard({
    super.key,
    required this.widthClass,
    required this.onMac,
    required this.open,
    required this.onToggle,
  });

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the daemon runs on a Mac.
  final bool onMac;

  /// Whether more than the title shows.
  final bool open;

  /// Opens or closes it.
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = context.t.toolchains.guide;
    final examples = [
      for (final example in context.t.guideExamples(onMac: onMac)) ExampleView(example, key: ValueKey(example.yaml)),
    ];
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      trailing: AppButton(
        open ? t.collapse : t.expand,
        semanticLabel: context.t.common.about(action: open ? t.collapse : t.expand, name: t.title),
        small: true,
        onPressed: onToggle,
      ),
      children: [
        if (open) ...[
          Note(t.intro),
          const SizedBox(height: 12),
          // Beside each other only in Regular, whose one column is the widest one.
          if (widthClass == WidthClass.regular)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [for (final example in examples) Expanded(child: example)],
            )
          else
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: examples),
          const SizedBox(height: 4),
          Note(t.neither.withoutTicks),
          LinkText(t.docs, 'https://github.com/RabinApps/kinhin/blob/main/docs/toolchains.md#per-project-toolchains'),
        ],
      ],
    );
  }
}

/// Lines for a config file, with a title, a note and Copy.
class ExampleView extends StatelessWidget {
  /// Shows [example].
  const ExampleView(this.example, {super.key});

  /// The lines and what they do.
  final ConfigExample example;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(example.title, style: text.labelMedium),
        const SizedBox(height: 2),
        Text(example.note, style: text.bodySmall),
        CodeBox(example.yaml),
        const SizedBox(height: 8),
        CopyButton(example.yaml, name: example.title),
      ],
    );
  }
}
