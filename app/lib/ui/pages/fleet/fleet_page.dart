import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/fleet_overview.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/queue_eta.dart';
import '../../../state/config_controller.dart';
import '../../../state/eta_controller.dart';
import '../../../state/fleet_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/shell_model.dart';
import '../../components/app_banner.dart';
import '../../components/basics.dart';
import '../../components/daemon_banners.dart';
import '../../components/live.dart';
import '../../components/page_layout.dart';
import '../../sheets/edit_config_sheet.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'eta_card.dart';
import 'fleet_actions.dart';
import 'fleet_cards.dart';
import 'fleet_text.dart';
import 'queue_card.dart';

/// The badge with the fleet's state: beside the page's title, or in the Narrow header.
class FleetStateBadge extends StatelessWidget {
  /// Creates the badge.
  const FleetStateBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.select((FleetController fleet) => fleet.state);
    final colors = context.colors;
    return AppBadge(
      context.t.stateWord(state),
      color: switch (state) {
        FleetState.running => colors.ok,
        FleetState.unreachable => colors.error,
        FleetState.paused || FleetState.starting || FleetState.stopping => colors.warn,
        FleetState.checking || FleetState.stopped => null,
      },
    );
  }
}

/// The fleet: its runtimes with their instances, the jobs that run and the jobs that wait.
class FleetPage extends StatelessWidget {
  /// Creates the page.
  const FleetPage({super.key, required this.widthClass, this.now = DateTime.now});

  /// The window's class.
  final WidthClass widthClass;

  /// The clock that the waiting times count to.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) => WhileShown(
    controllers: [context.read<EtaController>(), context.read<ConfigController>()],
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final fleet = context.watch<FleetController>();
    final eta = context.watch<EtaController>();
    final status = fleet.value;
    final changing = fleet.state == FleetState.starting || fleet.state == FleetState.stopping;
    return PageLayout(
      widthClass: widthClass,
      title: context.t.sections.fleet,
      badges: [const FleetStateBadge(), if (widthClass.hasSidebar) AppBadge(context.t.fleet.daemonBadge)],
      actions: fleetActions(context),
      banners: _banners(context, fleet),
      columns: [
        if (status != null && status.running && !changing)
          for (final cards in _columns(
            FleetOverview(status, now: now()),
            // A daemon without estimates has no card for them.
            eta.failure is DaemonTooOld ? null : eta.value,
          ))
            [
              for (final card in cards)
                // What the daemon said last stays on screen, greyed, while it does not answer.
                Opacity(opacity: fleet.failure == null ? 1 : 0.5, child: card),
            ],
      ],
    );
  }

  List<Widget> _banners(BuildContext context, FleetController fleet) {
    final t = context.t;
    final colors = context.colors;
    final status = fleet.value;
    final retry = startRetry(status);
    final retryNote = retry == null ? null : t.fleet.notes.retry(time: TimeOfDay.fromDateTime(retry).format(context));
    final configWarning = t.configWarning(status, reason: context.select((ConfigController config) => config.notInUse));
    Widget note(String text) => Text(text, style: Theme.of(context).textTheme.bodySmall);
    Widget error(String text) => AppBanner(text, widthClass: widthClass, color: colors.error);
    return [
      if (fleet.failure case final failure?) notRespondingBanner(context, failure, widthClass: widthClass),
      if (fleet.diskPressureNotice case final notice?)
        AppBanner(
          notice,
          widthClass: widthClass,
          color: colors.warn,
          action: AppButton(
            t.common.dismiss,
            small: true,
            semanticLabel: t.fleet.actionNamed.dismissDisk,
            onPressed: fleet.dismissDiskPressure,
          ),
        ),
      if (configWarning != null) error(configWarning),
      ?newConfigBanner(context, widthClass: widthClass),
      if (fleetError(status) case final text?)
        AppBanner(
          [text, ?retryNote].join('\n'),
          widthClass: widthClass,
          color: colors.error,
          action: hasNoFleet(status)
              ? _repair(context)
              : isTokenError(status)
              ? _accounts(context)
              : isIsolationError(status)
              ? AppButton(
                  t.sections.isolation,
                  small: true,
                  onPressed: () => context.read<ShellModel>().select(Section.isolation),
                )
              : null,
        ),
      if (waitingReasons(status) case final reasons when reasons.isNotEmpty)
        AppBanner(
          reasons.join('\n'),
          widthClass: widthClass,
          color: colors.warn,
          action: AppButton(
            t.sections.runtimes,
            small: true,
            onPressed: () => context.read<ShellModel>().select(Section.runtimes),
          ),
        ),
      ...daemonBanners(context, widthClass: widthClass),
      if (fleet.state == FleetState.checking) note(t.fleet.notes.checking),
      if (fleet.state == FleetState.starting) note(t.fleet.notes.starting),
      if (fleet.state == FleetState.stopping) note(t.fleet.notes.stopping),
      if (fleet.state == FleetState.stopped)
        if (retryNote == null) note(t.fleet.notes.stopped) else if (fleetError(status) == null) note(retryNote),
      if (status case FleetStatus(paused: true, autoResume: true, :final pollInterval))
        note(pollInterval == null ? t.fleet.notes.autoResume : t.fleet.notes.autoResumeEvery(seconds: pollInterval)),
    ];
  }

  Widget _accounts(BuildContext context) => AppButton(
    context.t.sections.accounts,
    small: true,
    onPressed: () => context.read<ShellModel>().select(Section.accounts),
  );

  /// Leads to what a daemon without a fleet lacks; null when no page has it.
  Widget? _repair(BuildContext context) {
    final t = context.t;
    return switch (context.select((HostController host) => host.value?.setupProblem)) {
      SetupProblem.noAccounts || SetupProblem.noToken => _accounts(context),
      SetupProblem.configInvalid || SetupProblem.unsupported => AppButton(
        t.runtimesPage.editYaml,
        small: true,
        onPressed: () => showEditConfig(context),
      ),
      _ => null,
    };
  }

  /// The cards of each column (`flutter-design.md`, "Desktop widths"). A card keeps its column when its content changes.
  List<List<Widget>> _columns(FleetOverview overview, QueueEta? eta) {
    final runtimes = [
      for (final lane in overview.lanes) RuntimeCard(lane, key: ValueKey(lane.runtime.raw), widthClass: widthClass),
    ];
    final work = [
      CurrentJobsCard(overview.currentJobs, widthClass: widthClass, eta: eta),
      QueuedWorkCard(overview, widthClass: widthClass, eta: eta),
    ];
    final queue = [
      QueueSummaryCard(overview, widthClass: widthClass),
      if (eta != null) EtaCard(eta, widthClass: widthClass),
      if (overview.status.imageNotice case final notice?) _ImageNotice(notice),
    ];
    return switch (widthClass) {
      WidthClass.narrow || WidthClass.compact || WidthClass.regular => [
        [...queue, ...runtimes, ...work],
      ],
      // The first runtime gets a column of its own only if there are others to fill the next one.
      WidthClass.extraWide when runtimes.length > 1 => [
        [runtimes.first],
        runtimes.sublist(1),
        [...queue, ...work],
      ],
      WidthClass.wide || WidthClass.extraWide => [
        runtimes,
        [...queue, ...work],
      ],
    };
  }
}

/// Which image is being made while jobs use the one before it.
class _ImageNotice extends StatelessWidget {
  const _ImageNotice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: Theme.of(context).textTheme.bodySmall);
}
