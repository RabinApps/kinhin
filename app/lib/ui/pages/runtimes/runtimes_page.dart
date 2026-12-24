import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/base_images.dart';
import '../../../models/runtimes/runtime_edits.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/config_file.dart';
import '../../../schema/host_info.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/app_banner.dart';
import '../../components/basics.dart';
import '../../components/daemon_banners.dart';
import '../../components/live.dart';
import '../../components/page_layout.dart';
import '../../components/run_action.dart';
import '../../sheets/edit_config_sheet.dart';
import '../../sheets/install_sheet.dart';
import '../../sheets/linux_runtime_sheet.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'capacity_card.dart';
import 'routes_card.dart';
import 'runtime_card.dart';
import 'save_settings.dart';
import 'split_card.dart';

/// Where jobs run, how many at once, and which go where.
class RuntimesPage extends StatelessWidget {
  /// Creates the page.
  const RuntimesPage({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => WhileShown(
    controllers: [context.read<ConfigController>(), context.read<RuntimesController>()],
    child: _Page(widthClass),
  );
}

class _Page extends StatelessWidget {
  const _Page(this.widthClass);

  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage;
    final config = context.watch<ConfigController>();
    final host = context.watch<HostController>();
    final runtimes = context.watch<RuntimesController>();
    final banners = [
      ...connectionBanners(context, [config, host, runtimes], widthClass: widthClass),
      ...notAppliedBanner(context, widthClass: widthClass),
      if (config.value?.problem case final problem?)
        AppBanner(
          words.configProblem.banner(reason: problem),
          widthClass: widthClass,
          color: context.colors.error,
          action: AppButton(words.editYaml, small: true, onPressed: () => showEditConfig(context)),
        ),
    ];
    if (config.value?.config == null && config.value?.problem != null) {
      return PageLayout(
        widthClass: widthClass,
        title: t.sections.runtimes,
        subtitle: words.configProblem.subtitle,
        banners: banners,
        columns: [
          [_ReadOnly(widthClass)],
        ],
      );
    }
    final (loaded, machine) = (config.value?.config, host.value);
    if (loaded == null || machine == null) {
      return PageLayout(widthClass: widthClass, title: t.sections.runtimes, subtitle: words.subtitle, banners: banners);
    }
    final view = RuntimesView(
      settings: RuntimeSettings(loaded, hasTart: machine.runtimes.contains(RuntimeId.tart)),
      host: machine,
      status: runtimes.value,
      enabled: config.failure == null,
    );
    return PageLayout(
      widthClass: widthClass,
      title: t.sections.runtimes,
      subtitle: words.subtitle,
      banners: banners,
      actions: [
        if (_lacksLinux(view))
          AppButton(
            words.linux.open,
            onPressed: view.enabled && runtimes.canAct && !runtimes.busy ? () => _setUpLinux(context) : null,
          ),
      ],
      columns: _columns(view),
      footer: ApplyBar(widthClass: widthClass),
    );
  }

  /// A Mac runs macOS jobs by itself; Linux jobs need a choice.
  static bool _lacksLinux(RuntimesView view) =>
      view.host.system == HostSystem.macos &&
      view.settings.stateOf(RuntimeId.appleContainer) != PoolState.on &&
      view.settings.stateOf(RuntimeId.docker) != PoolState.on &&
      !view.settings.tartRunsLinux;

  static Future<void> _setUpLinux(BuildContext context) async {
    final runtime = await chooseLinuxRuntime(context);
    if (runtime == null || !context.mounted) return;
    final runtimes = context.read<RuntimesController>();
    final tool = runtimes.value!.tools[runtime]!;
    if (!tool.installed) return showInstall(context, runtime, runtimes.value!);
    final turnedOn = await saveSettings(
      context,
      (now) => [
        ...switchEdits(runtime, now, on: true),
        if (runtime == RuntimeId.tart) const SetValues({'base_image': ImageCatalog.defaultTartLinux}),
      ],
    );
    if (turnedOn && tool.serviceRunning == false && context.mounted) {
      await runAction(context, runtimes.startContainerService, failureTitle: context.t.runtimesPage.tool.startFailed);
    }
  }

  /// The cards of each column (`flutter-design.md`, "Desktop widths").
  List<List<Widget>> _columns(RuntimesView view) {
    final capacity = CapacityCard(widthClass: widthClass);
    final split = SplitCard(widthClass: widthClass);
    final routes = RoutesCard(view.settings, widthClass: widthClass, enabled: view.enabled);
    List<Widget> cards(Set<RuntimeId> wanted) => [
      for (final runtime in view.host.runtimes)
        if (wanted.contains(runtime))
          RuntimeSettingsCard(runtime, view, key: ValueKey(runtime.raw), widthClass: widthClass),
    ];
    const all = {RuntimeId.tart, RuntimeId.appleContainer, RuntimeId.docker, RuntimeId.host};
    const macOnly = {RuntimeId.tart, RuntimeId.appleContainer};
    final hasMacOnly = view.host.runtimes.any(macOnly.contains);
    return switch (widthClass) {
      WidthClass.narrow || WidthClass.compact || WidthClass.regular => [
        [capacity, split, ...cards(all), routes],
      ],
      WidthClass.extraWide when hasMacOnly => [
        [capacity, split],
        cards(macOnly),
        [
          ...cards(const {RuntimeId.docker, RuntimeId.host}),
          routes,
        ],
      ],
      WidthClass.wide || WidthClass.extraWide => [
        [capacity, split, routes],
        cards(all),
      ],
    };
  }
}

class _ReadOnly extends StatelessWidget {
  const _ReadOnly(this.widthClass);

  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(widthClass.cardPadding),
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border.all(color: context.colors.line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(context.t.runtimesPage.configProblem.readOnly, style: Theme.of(context).textTheme.bodySmall),
  );
}
