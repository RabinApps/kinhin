import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/fleet_overview.dart';
import '../../../schema/queue_eta.dart';
import '../../../state/fleet_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/line_icon.dart';
import '../../components/on_mac.dart';
import '../../components/run_action.dart';
import '../../components/runtime_tile.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'fleet_text.dart';

/// The jobs that wait, what to run next, and what to do with all of a forge's.
class QueuedWorkCard extends StatelessWidget {
  /// Creates the card.
  const QueuedWorkCard(this.overview, {super.key, required this.widthClass, this.eta});

  /// The fleet.
  final FleetOverview overview;

  /// The window's class.
  final WidthClass widthClass;

  /// When each job will be done.
  final QueueEta? eta;

  @override
  Widget build(BuildContext context) {
    final t = context.t.fleet.queue;
    final accounts = overview.status.forges;
    final pins = overview.pinnedTotal;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: context.t.queueSummary(overview),
      children: [
        for (final job in overview.queue)
          // With one pinned job there is no order to change.
          if (pins > 1 && job.id != null)
            _MovableJobRow(job, key: ValueKey(job.id), left: eta?.queued[job.id], pins: pins)
          else
            _QueuedJobRow(job, left: eta?.queued[job.id], pins: pins),
        if (overview.queueOverflow case final more when more > 0) Note(t.more(n: more)),
        if (pins > 0)
          Note(switch ((pins > 1, context.onMac)) {
            (true, true) => t.dragNote,
            (true, false) => t.dragNoteMachine,
            (false, true) => t.pinnedNote,
            (false, false) => t.pinnedNoteMachine,
          }),
        if (overview.queue.isEmpty && overview.queueTotal == 0)
          Note(accounts != null && accounts.isEmpty ? t.noForges : t.none),
        for (final account in overview.accountsWithQueue) _AccountRow(account),
      ],
    );
  }
}

/// Requeue and Skip for the waiting jobs of one account.
class _AccountRow extends StatelessWidget {
  const _AccountRow(this.account);

  final AttachedForge account;

  @override
  Widget build(BuildContext context) {
    final t = context.t.fleet;
    final controller = context.read<FleetController>();
    final canAct = context.select((FleetController fleet) => fleet.canAct);
    AppButton button(String label, String spoken, Future<void> Function(AttachedForge) action, String failureTitle) =>
        AppButton(
          label,
          small: true,
          semanticLabel: spoken,
          onPressed: canAct ? () => runAction(context, () => action(account), failureTitle: failureTitle) : null,
        );
    return AppRow(
      title: account.account,
      buttons: [
        button(
          t.actions.requeue,
          t.actionNamed.requeue(account: account.account),
          controller.requeue,
          t.actionFailed.requeue,
        ),
        button(t.actions.skip, t.actionNamed.skip(account: account.account), controller.skip, t.actionFailed.skip),
      ],
    );
  }
}

/// Puts the job [id] at [place] among the pinned jobs.
Future<void> _pinAt(BuildContext context, String id, String name, int place) => runAction(
  context,
  () => context.read<FleetController>().pinJob(id, index: place),
  failureTitle: context.t.fleet.actionFailed.pinJob(name: name),
);

/// A row that can be dragged onto a pinned one, which takes its place. The menu of a pinned row's handle does the same
/// without a pointer.
class _MovableJobRow extends StatelessWidget {
  const _MovableJobRow(this.job, {super.key, required this.pins, this.left});

  final QueuedJob job;
  final int pins;
  final Duration? left;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canAct = context.select((FleetController fleet) => fleet.canAct);
    final handle = Draggable<QueuedJob>(
      data: job,
      maxSimultaneousDrags: canAct ? 1 : 0,
      feedback: Material(
        type: MaterialType.transparency,
        child: AppBadge(job.name, color: colors.accentText),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: switch (job.pinPlace) {
          final place? => _MoveButton(job, place, last: pins - 1),
          null => const SizedBox.square(dimension: 28, child: Center(child: LineIconView(LineIcon.menu))),
        },
      ),
    );
    final place = job.pinPlace;
    if (place == null) return _QueuedJobRow(job, left: left, handle: handle, pins: pins);
    return DragTarget<QueuedJob>(
      onWillAcceptWithDetails: (dragged) => dragged.data.id != job.id,
      onAcceptWithDetails: (dragged) => _pinAt(context, dragged.data.id!, dragged.data.name, place),
      builder: (context, over, _) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: over.isEmpty ? Colors.transparent : colors.accent, width: 3)),
        ),
        child: _QueuedJobRow(job, left: left, handle: handle, pins: pins),
      ),
    );
  }
}

class _MoveButton extends StatelessWidget {
  const _MoveButton(this.job, this.place, {required this.last});

  final QueuedJob job;
  final int place;
  final int last;

  @override
  Widget build(BuildContext context) {
    final t = context.t.fleet;
    final canAct = context.select((FleetController fleet) => fleet.canAct);
    MenuItemButton move(String label, int to) => MenuItemButton(
      onPressed: canAct && to >= 0 && to <= last ? () => _pinAt(context, job.id!, job.name, to) : null,
      child: Text(label),
    );
    return MenuAnchor(
      menuChildren: [move(t.actions.moveUp, place - 1), move(t.actions.moveDown, place + 1)],
      builder: (context, menu, _) => IconButton(
        tooltip: t.queue.move(name: job.name),
        onPressed: menu.open,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 28, height: 28),
        style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: const LineIconView(LineIcon.menu),
      ),
    );
  }
}

class _QueuedJobRow extends StatelessWidget {
  const _QueuedJobRow(this.job, {required this.pins, this.left, this.handle});

  final QueuedJob job;
  final int pins;
  final Duration? left;
  final Widget? handle;

  Widget? _button(BuildContext context) {
    final id = job.id;
    if (id == null) return null;
    final t = context.t.fleet;
    final controller = context.read<FleetController>();
    final canAct = context.select((FleetController fleet) => fleet.canAct);
    final (label, spoken, action, failureTitle) = job.pinned
        ? (
            t.actions.clearNext,
            t.actionNamed.clearNext(name: job.name),
            controller.unpinJob,
            t.actionFailed.unpinJob(name: job.name),
          )
        : (
            t.actions.runNext,
            t.actionNamed.runNext(name: job.name),
            controller.pinJob,
            t.actionFailed.pinJob(name: job.name),
          );
    return AppButton(
      label,
      small: true,
      semanticLabel: spoken,
      onPressed: canAct ? () => runAction(context, () => action(id), failureTitle: failureTitle) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tile = switch (job.runtime) {
      final runtime? => RuntimeTile(runtime, small: true),
      null => null,
    };
    return AppRow(
      highlighted: job.pinned,
      leading: handle == null ? tile : Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [handle!, ?tile]),
      place: context.t.queuePlace(job, pins: pins),
      title: job.name,
      badge: job.pinned ? AppBadge(context.t.fleet.queue.next, color: context.colors.accentText) : null,
      lines: context.t.queuedJobLines(job, left: left),
      buttons: [?_button(context)],
    );
  }
}
