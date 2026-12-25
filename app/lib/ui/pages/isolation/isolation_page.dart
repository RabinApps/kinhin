import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/host_info.dart';
import '../../../schema/sandbox_status.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/isolation_controller.dart';
import '../../../state/live_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/daemon_banners.dart';
import '../../components/live.dart';
import '../../components/open_target.dart';
import '../../components/page_layout.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'account_level.dart';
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
          ...connectionBanners(context, [
            // Without the sandbox status the rest of the page works, and the Sandbox card says what is not known.
            if (controller.failure is! DaemonTooOld) controller,
            configFile,
            host,
          ], widthClass: widthClass),
          ...notAppliedBanner(context, widthClass: widthClass),
          if (file?.problem case final problem?)
            AppBanner(
              problem,
              widthClass: widthClass,
              color: context.colors.error,
              action: AppButton(t.isolation.openConfig, small: true, onPressed: () => openFileAt(context, file!.path)),
            ),
          if (sandbox != null && info != null) ?_attacked(info.system, sandbox),
        ],
        columns: [
          if (file != null && info != null && (sandbox != null || controller.failure != null))
            ..._columns(info, file.config, sandbox),
        ],
      ),
    );
  }

  /// What is known of attacks on the [sandbox] of [system]. On a Mac hostile jobs attacked it, and what they reached needs
  /// a task that runs as the user. A daemon that does not know the sandbox users there has another sandbox than that. On
  /// Linux nobody attacked the sandbox of this daemon yet, so nothing may call it tested.
  Widget? _attacked(HostSystem system, SandboxStatus sandbox) {
    final t = context.t.isolation.banner;
    final ownUser = sandbox.ownUserAllowed ?? true;
    final onMac = system == HostSystem.macos;
    final message = switch (system) {
      HostSystem.macos when sandbox.users != null => ownUser ? t.ownUserAllowed : t.ownUserOff,
      HostSystem.linux => t.linux,
      _ => null,
    };
    if (message == null) return null;
    return _AttacksBanner(message, isWarning: ownUser || !onMac, widthClass: widget.widthClass, onMac: onMac);
  }

  /// The cards of each column (`flutter-design.md`, "Desktop widths"). Without [config], which does not load, the cards
  /// about it are left out: what they would show is not what applies.
  ///
  /// A daemon that cannot say anything about the [sandbox] still has the settings. They stay usable, and the sandbox
  /// counts as not checked.
  List<List<Widget>> _columns(HostInfo info, Config? config, SandboxStatus? sandbox) {
    // What the daemon said last stays on screen, greyed, while it does not answer.
    Widget greyed(Widget card, LiveController<Object> source) =>
        Opacity(opacity: source.failure == null ? 1 : 0.5, child: card);
    Widget written(Widget card) => greyed(card, context.read<ConfigController>());
    Widget found(Widget card) => greyed(card, context.read<IsolationController>());
    final widthClass = widget.widthClass;
    final onMac = info.system == HostSystem.macos;
    final hasTart = info.runtimes.contains(RuntimeId.tart);
    final overview = config == null ? null : IsolationOverview(config, hasTart: hasTart);
    final rules = [
      LevelsCard(widthClass: widthClass, system: info.system),
      if (overview != null) ...[
        written(JobsCard(overview, widthClass: widthClass, onMac: onMac, gvisorInstalled: sandbox?.gvisorInstalled)),
        if (overview.accounts.isNotEmpty)
          written(AccountsCard(overview, widthClass: widthClass, refused: refusedAccounts(context, overview))),
      ],
    ];
    final runners = [if (overview != null && hasTart) written(RunnersCard(overview, widthClass: widthClass))];
    // There is no sandbox for Windows.
    final sandboxed = info.system != HostSystem.windows;
    final profile = [
      if (sandbox?.profiles case final profiles? when sandboxed && profiles.isNotEmpty)
        found(
          ProfileCard(
            profiles,
            widthClass: widthClass,
            onMac: onMac,
            chosen: _profile,
            onChosen: (name) => setState(() => _profile = name),
          ),
        ),
      CacheCard(widthClass: widthClass),
    ];
    final t = context.t.isolation;
    final isolation = context.read<IsolationController>();
    final unchecked = [
      if (sandboxed && sandbox?.engine == null) t.engine.title,
      // Only a Mac asks whether tasks may run as the user, and only a Mac has other users for them.
      if (onMac) ...[if (sandbox?.ownUserAllowed == null) t.ownUser.title, if (sandbox?.users == null) t.users.title],
    ];
    final engine = [
      if (sandbox?.engine case final checks? when sandboxed)
        found(
          EngineCard(
            checks,
            installCommand: sandbox!.engineInstallCommand,
            // Elsewhere it takes root, which only a terminal has.
            onInstall: onMac && isolation.canInstallEngine && !isolation.isInstallingEngine
                ? () => runAction(context, isolation.installEngine, failureTitle: t.engine.installFailed)
                : null,
            widthClass: widthClass,
            onMac: onMac,
          ),
        ),
      if (sandbox?.ownUserAllowed case final isAllowed? when onMac)
        found(OwnUserCard(isAllowed: isAllowed, canChange: sandbox!.canAllowOwnUser, widthClass: widthClass)),
      if (sandbox?.users case final users?) found(SandboxUsersCard(users, widthClass: widthClass)),
      if (unchecked.isNotEmpty) UncheckedCard(unchecked, widthClass: widthClass),
      if (overview != null) written(HostCard(overview, widthClass: widthClass, onMac: onMac)),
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

/// What is known of attacks on the sandbox, and what it leaves open.
class _AttacksBanner extends StatelessWidget {
  const _AttacksBanner(this.message, {required this.isWarning, required this.widthClass, required this.onMac});

  final String message;
  final bool isWarning;
  final WidthClass widthClass;
  final bool onMac;

  @override
  Widget build(BuildContext context) => AppBanner(
    message,
    widthClass: widthClass,
    color: isWarning ? context.colors.warn : context.colors.accentText,
    action: AppButton(
      context.t.isolation.reach.details,
      small: true,
      onPressed: () => showSheet<void>(context, (_) => ReachSheet(onMac: onMac)),
    ),
  );
}
