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
          if (sandbox != null && info != null && info.system != HostSystem.windows)
            _HostileJobsBanner(widthClass: widthClass, onMac: onMac, ownUserAllowed: sandbox.ownUserAllowed),
        ],
        columns: [
          if (file != null && info != null && (sandbox != null || controller.failure != null))
            ..._columns(info, file.config, sandbox),
        ],
      ),
    );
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
        written(
          JobsCard(
            overview,
            widthClass: widthClass,
            onMac: onMac,
            gvisorInstalled: sandbox?.gvisorInstalled,
            isUnchecked: sandbox == null,
          ),
        ),
        if (overview.accounts.isNotEmpty)
          written(AccountsCard(overview, widthClass: widthClass, refused: refusedAccounts(context, overview))),
      ],
    ];
    final runners = [if (overview != null && hasTart) written(RunnersCard(overview, widthClass: widthClass))];
    // There is no sandbox for Windows.
    final sandboxed = info.system != HostSystem.windows;
    final profile = [
      if (sandboxed && sandbox != null)
        found(
          ProfileCard(
            sandbox.profiles,
            widthClass: widthClass,
            onMac: onMac,
            chosen: _profile,
            onChosen: (name) => setState(() => _profile = name),
          ),
        ),
      CacheCard(widthClass: widthClass),
    ];
    final engine = [
      if (sandbox == null) ...[
        if (sandboxed) UncheckedCard(widthClass: widthClass, onMac: onMac),
      ] else ...[
        if (sandboxed) found(EngineCard(sandbox, widthClass: widthClass, onMac: onMac)),
        if (onMac) found(OwnUserCard(widthClass: widthClass)),
        if (sandbox.users case final users?) found(SandboxUsersCard(users, widthClass: widthClass)),
      ],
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
