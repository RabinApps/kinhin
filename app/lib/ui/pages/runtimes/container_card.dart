import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/capacity_draft.dart';
import '../../../models/runtimes/container_pool_draft.dart';
import '../../../models/runtimes/idle_floors.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../state/capacity_controller.dart';
import '../../components/app_dialog.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../theme/colors.dart';
import '../../words/runtimes_text.dart';
import 'capacity_card.dart';
import 'container_pool_sheet.dart';
import 'linux_image_box.dart';
import 'runtime_card.dart';
import 'save_settings.dart';
import 'setting_box.dart';

/// The image of Apple container and its named pools.
class ContainerPoolSettings extends StatelessWidget {
  /// Creates the settings. The view's settings have a `container:` section.
  const ContainerPoolSettings(this.view, {super.key});

  /// What there is to show.
  final RuntimesView view;

  @override
  Widget build(BuildContext context) {
    final words = context.t.runtimesPage;
    final container = view.settings.container!;
    void open(ContainerPool? pool) =>
        showSheet<void>(context, (_) => ContainerPoolSheet(container, original: pool)).ignore();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinuxImageBox(RuntimeId.appleContainer, view, image: container.image, baseImage: container.baseImage),
        RowBox(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Tooltip(
              message: words.idle.withoutRestart,
              child: CapacityStepper(
                CapacityField.containerMinIdle,
                label: words.idle.keepIdle,
                help: words.idle.defaultPoolHint,
                floors: const {IdleFloor.container},
              ),
            ),
          ),
        ),
        SettingBox(
          title: words.pools.title,
          buttons: [AppButton(words.pools.add, small: true, onPressed: view.enabled ? () => open(null) : null)],
          children: [
            if (container.pools.isEmpty) Text(words.pools.none, style: Theme.of(context).textTheme.bodySmall),
            for (final pool in container.pools)
              _Pool(
                pool,
                view,
                key: ValueKey(pool.name),
                takesUnmatched: container.defaultPool == pool,
                onEdit: () => open(pool),
              ),
          ],
        ),
      ],
    );
  }
}

class _Pool extends StatelessWidget {
  const _Pool(this.pool, this.view, {super.key, required this.takesUnmatched, required this.onEdit});

  final ContainerPool pool;
  final RuntimesView view;
  final bool takesUnmatched;
  final VoidCallback onEdit;

  Future<void> _remove(BuildContext context) async {
    final t = context.t;
    final sure = await confirmDanger(
      context,
      title: t.runtimesPage.pools.removeTitle(name: pool.name),
      message: t.runtimesPage.pools.removeMessage,
      confirm: t.common.remove,
    );
    if (!sure || !context.mounted) return;
    await saveSettings(context, (now) => removePoolEdits(now.container!, pool));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.pools;
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final built = view.status?.tools[RuntimeId.appleContainer]?.builtImages?.contains(pool.image);
    final issue = context.watch<CapacityController>().issueOf(const {IdleFloor.pool}, name: pool.name);
    Widget button(String label, String name, VoidCallback onPressed) => Semantics(
      label: name,
      button: true,
      excludeSemantics: true,
      onTap: view.enabled ? onPressed : null,
      child: AppButton(label, small: true, onPressed: view.enabled ? onPressed : null),
    );
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(pool.name, style: text.labelLarge),
              if (!pool.enabled) AppBadge(words.off),
              if (built != null) AppBadge(built ? words.built : words.notBuilt, color: built ? colors.ok : colors.warn),
            ],
          ),
          for (final line in t.poolLines(pool, takesUnmatched: takesUnmatched, built: built))
            Text(line, style: text.bodySmall),
          if (issue != null) Text(t.idleProblem(issue), style: text.bodySmall!.copyWith(color: colors.error)),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              button(words.edit, words.editNamed(name: pool.name), onEdit),
              button(t.common.remove, words.removeNamed(name: pool.name), () => _remove(context).ignore()),
              IntrinsicWidth(
                child: AppCheckbox(
                  words.kDefault,
                  value: pool.isMarked,
                  onChanged: view.enabled
                      ? (on) => saveSettings(context, (now) => defaultPoolEdits(now.container!, pool.name, on: on))
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
