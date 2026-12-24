import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/capacity.dart';
import '../../../models/runtimes/runtime_edits.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/config_file.dart';
import '../../../state/split_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/runtime_tile.dart';
import '../../sheets/edit_config_sheet.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../../words/runtimes_text.dart';
import 'add_route_sheet.dart';
import 'commit_field.dart';
import 'save_settings.dart';

/// Which jobs go where: the routes, the runtime for all other jobs, and the labels.
class RoutesCard extends StatelessWidget {
  /// Creates the card for [settings]. With [enabled] false it only shows them.
  const RoutesCard(this.settings, {super.key, required this.widthClass, required this.enabled});

  /// The settings in the file.
  final RuntimeSettings settings;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether they can be changed now.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.routes;
    final split = context.watch<SplitController>();
    final budget = split.budget;
    final caps = split.caps;
    final defaults = defaultableRuntimes(budget?.pools ?? const []);

    Widget labels(String label, String key, List<String> value) => CommitField(
      label: label,
      value: value.join(', '),
      onCommit: enabled
          ? (text) => saveSettings(
              context,
              (_) => [
                SetValues({key: labelsOrNone(parseLabels(text))}),
              ],
            )
          : null,
    );
    return AppCard(
      widthClass: widthClass,
      title: words.title,
      subtitle: words.subtitle,
      children: [
        if (caps != null)
          for (final MapEntry(key: runtime, value: count) in starvedRoutes(settings, caps).entries)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AppBanner(
                t.runtimesPage.split.starved(n: count, name: t.runtimeName(runtime)),
                widthClass: widthClass,
                color: context.colors.error,
              ),
            ),
        for (final route in settings.routes) _RouteRow(route, widthClass: widthClass, enabled: enabled),
        if (settings.routes.isEmpty) Note(words.none),
        const SizedBox(height: 8),
        AppButton(words.add, onPressed: enabled ? () => showSheet<void>(context, (_) => const AddRouteSheet()) : null),
        const SizedBox(height: 14),
        if (budget != null && defaults.length > 1)
          AppSelect<RuntimeId>(
            label: words.defaultRuntime,
            help: words.defaultHelp,
            value: budget.defaultRuntime,
            options: {for (final runtime in defaults) runtime: t.runtimeName(runtime)},
            onChanged: enabled
                ? (runtime) => saveSettings(context, (now) => [defaultRuntimeEdit(runtime, now, budget)])
                : null,
          )
        else if (budget != null)
          Text(
            words.unmatched(name: t.runtimeName(budget.defaultRuntime)),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const SizedBox(height: 14),
        FieldGrid(
          minWidth: 240,
          children: [
            labels(words.fleetLabels, 'labels', settings.labels),
            if (settings.container case final container?)
              labels(words.containerLabels, 'container.labels', container.labels),
          ],
        ),
        Note(words.labelsHelp),
        const SizedBox(height: 12),
        AppButton(t.runtimesPage.editYaml, small: true, onPressed: () => showEditConfig(context)),
        Note(words.yamlHelp),
      ],
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow(this.route, {required this.widthClass, required this.enabled});

  final JobRoute route;
  final WidthClass widthClass;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    void remove() => saveSettings(context, (_) => [RemoveEntry(ConfigList.routes, route.pattern)]).ignore();
    final onHost = route.runtime == RuntimeId.host;
    final unisolated = t.runtimesPage.card.unisolated;
    final name = t.runtimeShortName(route.runtime);
    final narrow = widthClass.isNarrow;
    final runtime = AppBadge(
      onHost && !narrow ? '$name · $unisolated' : name,
      color: onHost ? context.colors.error : null,
    );
    final workflow = t.runtimesPage.routes.workflow;
    return AppRow(
      leading: RuntimeTile(route.runtime, small: true),
      title: route.pattern,
      // At the end of the line, unless that leaves too little room for the pattern.
      badge: switch ((narrow, route.isWorkflow)) {
        (true, _) => runtime,
        (false, true) => Text(workflow, style: Theme.of(context).textTheme.bodySmall),
        _ => null,
      },
      trailing: narrow ? null : runtime,
      lines: [if (narrow && route.isWorkflow) workflow, if (narrow && onHost) unisolated],
      buttons: [
        AppButton(
          t.common.remove,
          semanticLabel: t.runtimesPage.routes.removeNamed(pattern: route.pattern),
          small: true,
          onPressed: enabled ? remove : null,
        ),
      ],
    );
  }
}
