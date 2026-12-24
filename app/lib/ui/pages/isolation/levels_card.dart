import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/host_info.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';

/// One level: what it protects ([yes]) and what it does not ([no]).
typedef _Level = ({
  String name,
  String badge,
  Color color,
  String summary,
  List<String> yes,
  List<String> no,
  bool isDefault,
});

/// The levels of isolation side by side. It explains; the level is set in `config.yaml`.
class LevelsCard extends StatelessWidget {
  /// Creates the card.
  const LevelsCard({super.key, required this.widthClass, required this.system});

  /// The window's class.
  final WidthClass widthClass;

  /// The daemon's system: only a Mac has virtual machines, and Windows has no sandbox.
  final HostSystem system;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.levels;
    final colors = context.colors;
    final onMac = system == HostSystem.macos;
    final levels = <_Level>[
      if (onMac)
        (
          name: t.vm.name,
          badge: t.vm.badge,
          color: colors.ok,
          summary: t.vm.summary.withoutTicks,
          yes: [t.vm.ownKernel, t.vm.oneRunner, t.vm.softnet],
          no: [t.vm.lan, t.vm.twoVms],
          isDefault: true,
        ),
      if (system != HostSystem.windows)
        (
          name: t.sandboxed.name,
          badge: t.sandboxed.badge,
          color: colors.accentText,
          summary: onMac ? t.sandboxed.summary : t.sandboxed.summaryMachine,
          yes: [t.sandboxed.writes, t.sandboxed.home, t.sandboxed.network],
          no: onMac ? [t.sandboxed.kernel, t.sandboxed.simulator] : [t.sandboxed.kernelMachine],
          isDefault: false,
        ),
      (
        name: t.none.name,
        badge: t.none.badge,
        color: colors.error,
        summary: t.none.summary,
        yes: [if (onMac) t.none.xcode],
        no: [t.none.files],
        isDefault: false,
      ),
    ];
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        // Beside each other only in Regular, whose one column is the widest one.
        if (widthClass == WidthClass.regular)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  for (final level in levels)
                    Expanded(
                      child: ChoiceBox(selected: level.isDefault, single: true, onTap: null, child: _LevelView(level)),
                    ),
                ],
              ),
            ),
          )
        else
          for (final level in levels) RowBox(child: _LevelView(level)),
      ],
    );
  }
}

class _LevelView extends StatelessWidget {
  const _LevelView(this.level);

  final _Level level;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(level.name, style: text.labelLarge),
              AppBadge(level.badge, color: level.color),
            ],
          ),
          Text(level.summary, style: text.bodySmall),
          for (final line in level.yes) Text('✓ $line', style: text.bodySmall),
          for (final line in level.no) Text('– $line', style: text.bodySmall),
        ],
      ),
    );
  }
}
