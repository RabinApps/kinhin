import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../schema/host_info.dart';
import '../../../schema/sandbox_status.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/isolation_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_dialog.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/live.dart';
import '../../components/page_layout.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'fleet_isolation_cards.dart';
import 'host_card.dart';
import 'levels_card.dart';
import 'reach_sheet.dart';
import 'sandbox_cards.dart';
import 'sandbox_users_cards.dart';

/// How jobs and tasks are kept apart from the machine and from each other: what `config.yaml` says, and whether the
/// sandbox is ready.
class IsolationPage extends StatefulWidget {
  /// Creates the page.
  const IsolationPage({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  State<IsolationPage> createState() => _IsolationPageState();
}

class _IsolationPageState extends State<IsolationPage> {
  // Here and not in its card, which moves to another column when the window grows.
  String? _profile;

  Future<void> _openConfig(String path) async {
    final t = context.t.isolation;
    if (await context.read<Desktop>().openPath(path) || !mounted) return;
    await showFailure(context, title: t.openConfigFailed, message: path);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final controller = context.watch<IsolationController>();
    final configFile = context.watch<ConfigController>();
    final host = context.watch<HostController>();
    final widthClass = widget.widthClass;
    final info = host.value;
    final sandbox = controller.value;
    final file = configFile.value;
    final onMac = info?.system == HostSystem.macos;
    return WhileShown(
      controllers: [controller, configFile],
      child: PageLayout(
        widthClass: widthClass,
        title: t.sections.isolation,
        subtitle: onMac ? t.isolation.subtitle : t.isolation.subtitleMachine,
        banners: [
          ...connectionBanners(context, [controller, configFile, host], widthClass: widthClass),
          if (file?.problem case final problem?)
            AppBanner(
              problem,
              widthClass: widthClass,
              color: context.colors.error,
              action: AppButton(t.isolation.openConfig, small: true, onPressed: () => _openConfig(file!.path)),
            ),
          if (sandbox != null && info != null && info.system != HostSystem.windows)
            _HostileJobsBanner(widthClass: widthClass, onMac: onMac, ownUserAllowed: sandbox.ownUserAllowed),
        ],
        columns: [
          if (sandbox != null && file != null && info != null)
            for (final cards in _columns(info, sandbox, file.config))
              [
                for (final card in cards)
                  // What the daemon said last stays on screen, greyed, while it does not answer.
                  Opacity(opacity: controller.failure == null ? 1 : 0.5, child: card),
              ],
        ],
      ),
    );
  }

  /// The cards of each column (`flutter-design.md`, "Desktop widths"). Without [config], which does not load, the cards
  /// about it are left out: what they would show is not what applies.
  List<List<Widget>> _columns(HostInfo info, SandboxStatus sandbox, Config? config) {
    final widthClass = widget.widthClass;
    final onMac = info.system == HostSystem.macos;
    final hasTart = info.runtimes.contains(RuntimeId.tart);
    final overview = config == null ? null : IsolationOverview(config, hasTart: hasTart);
    final rules = [
      LevelsCard(widthClass: widthClass, system: info.system),
      if (overview != null) ...[
        JobsCard(overview, widthClass: widthClass, onMac: onMac, gvisorInstalled: sandbox.gvisorInstalled),
        if (overview.accounts.isNotEmpty)
          AccountsCard(overview, widthClass: widthClass, refused: sandbox.refusedAccounts),
      ],
    ];
    final runners = [if (overview != null && hasTart) RunnersCard(overview, widthClass: widthClass)];
    // There is no sandbox for Windows.
    final sandboxed = info.system != HostSystem.windows;
    final profile = [
      if (sandboxed)
        ProfileCard(
          sandbox.profiles,
          widthClass: widthClass,
          onMac: onMac,
          chosen: _profile,
          onChosen: (name) => setState(() => _profile = name),
        ),
      CacheCard(widthClass: widthClass),
    ];
    final engine = [
      if (sandboxed) EngineCard(sandbox, widthClass: widthClass, onMac: onMac),
      if (onMac) OwnUserCard(widthClass: widthClass),
      if (sandbox.users case final users?) SandboxUsersCard(users, widthClass: widthClass),
      if (overview != null) HostCard(overview, widthClass: widthClass, onMac: onMac),
    ];
    return switch (widthClass) {
      WidthClass.narrow || WidthClass.compact || WidthClass.regular => [
        [...rules, ...runners, ...profile, ...engine],
      ],
      WidthClass.wide => [
        [...rules, ...runners],
        [...profile, ...engine],
      ],
      WidthClass.extraWide => [
        rules,
        [...runners, ...profile],
        engine,
      ],
    };
  }
}

/// What the tests against hostile jobs found. It is a warning only while tasks may run as the user themselves: every
/// limit it names needs one of those.
class _HostileJobsBanner extends StatelessWidget {
  const _HostileJobsBanner({required this.widthClass, required this.onMac, required this.ownUserAllowed});

  final WidthClass widthClass;
  final bool onMac;
  final bool ownUserAllowed;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation;
    final colors = context.colors;
    return AppBanner(
      switch ((ownUserAllowed, onMac)) {
        (true, true) => t.banner.ownUserAllowed,
        (true, false) => t.banner.ownUserAllowedMachine,
        (false, true) => t.banner.ownUserOff,
        (false, false) => t.banner.ownUserOffMachine,
      },
      widthClass: widthClass,
      color: ownUserAllowed ? colors.warn : colors.accentText,
      action: AppButton(
        t.reach.details,
        small: true,
        onPressed: () => showSheet<void>(context, (_) => ReachSheet(onMac: onMac)),
      ),
    );
  }
}
