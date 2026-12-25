import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/tasks.dart';
import '../../../state/host_controller.dart';
import '../../../state/shell_model.dart';
import '../../../state/task_detail_controller.dart';
import '../../../state/tasks_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../components/live.dart';
import '../../components/on_mac.dart';
import '../../components/page_layout.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'check_report.dart';
import 'run_history_card.dart';
import 'task_card.dart';
import 'task_list_cards.dart';
import 'task_sheet.dart';
import 'task_text.dart';

/// The open task: what it does, its last failure, a check, its runs, and the output of one of them.
class TaskDetailView extends StatelessWidget {
  /// Creates the view of the [TaskDetailController] above it.
  const TaskDetailView({super.key, required this.widthClass, required this.beside, required this.now});

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the list is beside it. Then it is no page of its own.
  final bool beside;

  /// The clock that the times count from.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TaskDetailController>();
    final open = controller.value;
    final text = Theme.of(context).textTheme;
    final banners = [
      ...connectionBanners(context, [controller], widthClass: widthClass),
      if (open != null) ?_failedRun(context, controller, open),
    ];
    final newest = open?.detail.runs.firstOrNull;
    final running = newest?.isRunning ?? false;
    final cards = [
      for (final card in open == null ? const <Widget>[] : _cards(context, controller, open, running: running))
        Opacity(opacity: controller.failure == null ? 1 : 0.5, child: card),
    ];
    final subtitle = open == null ? null : _subtitle(context, open, running: running);
    final buttons = open == null ? const <Widget>[] : _buttons(context, controller, open, running: running);
    if (!beside && !widthClass.isNarrow) {
      return PageLayout(
        widthClass: widthClass,
        title: controller.name,
        subtitle: subtitle,
        badges: [if (open != null) PlaceBadge(open.detail.summary.place)],
        actions: [if (open != null && !running) _switch(open), ...buttons],
        banners: [
          Align(alignment: AlignmentDirectional.centerStart, child: BackToTasks(context.t.tasks.back)),
          ...banners,
        ],
        columns: [cards],
      );
    }
    final head = [
      if (beside) Semantics(header: true, child: Text(controller.name, style: text.titleLarge)),
      if (subtitle != null) Text(subtitle, style: text.bodyMedium!.copyWith(color: context.colors.textMuted)),
      if (open != null)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [PlaceBadge(open.detail.summary.place), if (!running) _switch(open)],
        ),
      if (buttons.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: buttons),
    ];
    final column = [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: head),
      ...banners,
      ...cards,
    ];
    if (!beside) return PageLayout(widthClass: widthClass, title: controller.name, columns: [column]);
    return SingleChildScrollView(
      key: const PageStorageKey('task'),
      primary: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: column),
    );
  }

  /// The switch shares its line with buttons, so it is as high as they are.
  Widget _switch(OpenTask open) =>
      SizedBox(height: 32, child: Center(widthFactor: 1, child: TaskSwitch(open.detail.summary)));

  String _subtitle(BuildContext context, OpenTask open, {required bool running}) {
    final t = context.t;
    final summary = open.detail.summary;
    if (running) {
      final run = open.detail.runs.first;
      final start = run.startedAt.local;
      final time = t.clock(start.hour, start.minute);
      return [
        run.isWaiting ? t.tasks.running.waiting(time: time) : t.tasks.running.since(time: time),
        // The daemon counts the attempts when the run ends. Before that it says 0, which is not a number to show.
        if (summary.task.retries > 0 && run.attempts > 0)
          t.tasks.running.retries(used: run.attempts - 1, all: summary.task.retries),
      ].join(' · ');
    }
    final schedule = t.scheduleText(summary.task.schedule, localZone: _localZone(context));
    return switch (summary.nextRun) {
      final next? => t.tasks.nextRunAt(
        schedule: schedule,
        time: t.untilText(next.local, now: now()),
      ),
      null => schedule,
    };
  }

  List<Widget> _buttons(BuildContext context, TaskDetailController controller, OpenTask open, {required bool running}) {
    final t = context.t.tasks;
    final tasks = context.read<TasksController>();
    final canAct = context.select((TasksController tasks) => tasks.canAct) && controller.failure == null;
    if (running) {
      return [
        AppButton(
          t.cancelRun,
          onPressed: canAct
              ? () async {
                  await runAction(
                    context,
                    () => tasks.cancel(open.detail.runs.first.id),
                    failureTitle: t.failures.cancel,
                  );
                  await controller.refresh();
                }
              : null,
        ),
      ];
    }
    return [
      RunNowButton(
        open.detail.summary,
        kind: beside || widthClass.isNarrow ? ButtonKind.primary : ButtonKind.plain,
        onStarted: controller.showNewest,
      ),
      _editButton(context, open),
    ];
  }

  static String? _localZone(BuildContext context) =>
      context.select((TasksController tasks) => tasks.value?.localTimeZone);

  Widget _editButton(BuildContext context, OpenTask open, {bool small = false}) {
    final host = context.select((HostController host) => host.value);
    final controller = context.read<TaskDetailController>();
    final (canAct, canSave) = context.select((TasksController tasks) => (tasks.canAct, tasks.canSave));
    if (!canSave) return EditTasksButton(small: small);
    return AppButton(
      context.t.tasks.edit,
      small: small,
      onPressed: host == null || !canAct
          ? null
          : () async {
              await showTaskSheet(context, host: host, task: open.detail.summary.task, revision: open.detail.revision);
              // The next change starts from what was saved.
              await controller.refresh();
            },
    );
  }

  /// The banner of a newest run that went wrong.
  Widget? _failedRun(BuildContext context, TaskDetailController controller, OpenTask open) {
    final run = open.detail.runs.firstOrNull;
    if (run == null || !run.hasFailed) return null;
    return AppBanner(
      context.t.runMessage(run),
      widthClass: widthClass,
      color: context.colors.error,
      action: open.detail.summary.place == TaskListReplyTaskPlace.unavailable
          ? null
          : RunNowButton(
              open.detail.summary,
              label: context.t.common.retry,
              small: true,
              onStarted: controller.showNewest,
            ),
    );
  }

  List<Widget> _cards(BuildContext context, TaskDetailController controller, OpenTask open, {required bool running}) {
    final t = context.t.tasks;
    final run = open.run;
    final canCheck = context.select((TasksController tasks) => tasks.canCheck);
    final log = [
      if (run != null) _LogCard(run, open.log, widthClass: widthClass),
      if (running && !(run?.isWaiting ?? false)) Text(t.running.note, style: Theme.of(context).textTheme.bodySmall),
    ];
    return [
      // While it runs, its output is what the user came for.
      if (running) ...log,
      ListenableBuilder(
        listenable: controller.checker,
        builder: (context, _) => ActionCard(
          widthClass: widthClass,
          title: t.check.title,
          subtitle: t.check.subtitle,
          action: AppButton(
            t.check.button,
            small: true,
            onPressed:
                !canCheck ||
                    controller.checker.isRunning ||
                    !controller.canAct ||
                    open.detail.summary.place == TaskListReplyTaskPlace.unavailable
                ? null
                : controller.check,
          ),
          children: [
            CheckResult(
              controller.checker,
              never: !canCheck
                  ? t.check.needsNewer
                  : context.onMac
                  ? t.check.never
                  : t.check.neverMachine,
            ),
          ],
        ),
      ),
      RunHistoryCard(open, widthClass: widthClass, now: now(), onSelected: controller.show),
      if (!running) ...log,
      if (run != null && run.artifacts.isNotEmpty)
        AppCard(
          widthClass: widthClass,
          title: t.artifacts.title,
          subtitle: t.artifacts.subtitle,
          children: [
            for (final artifact in run.artifacts)
              AppRow(
                title: artifact.path,
                value: switch (artifact.bytes) {
                  final bytes? => context.t.fileSize(bytes),
                  null => '—',
                },
              ),
          ],
        ),
      _settings(context, open),
    ];
  }

  Widget _settings(BuildContext context, OpenTask open) {
    final t = context.t;
    final s = t.tasks.settings;
    final TaskDetailReply(:summary, :storedSecrets, :secretsProblem) = open.detail;
    final task = summary.task;
    final profile = task.profile;
    final d = t.tasks.isolationDetail;
    final hosts = {if (task.allows == ConfigTaskProfile.node) 'registry.npmjs.org', ...task.network};
    final sandboxed =
        summary.place == TaskListReplyTaskPlace.sandboxUser || summary.place == TaskListReplyTaskPlace.sandboxYou;
    return ActionCard(
      widthClass: widthClass,
      title: s.title,
      subtitle: s.subtitle,
      action: _editButton(context, open, small: true),
      children: [
        AppRow(
          title: s.schedule,
          value: t.scheduleText(task.schedule, localZone: _localZone(context)),
        ),
        AppRow(title: s.command, value: task.run),
        AppRow(
          title: s.isolation,
          lines: [
            switch (summary.place) {
              TaskListReplyTaskPlace.virtualMachine => task.runsIn == ConfigTaskRuntime.container ? d.container : d.vm,
              TaskListReplyTaskPlace.docker => d.docker,
              TaskListReplyTaskPlace.sandboxUser => d.sandboxUser(profile: profile),
              TaskListReplyTaskPlace.sandboxYou => d.sandboxYou(profile: profile),
              TaskListReplyTaskPlace.unavailable => summary.placeProblem ?? '',
              _ => '',
            },
          ],
          trailing: PlaceBadge(summary.place),
        ),
        AppRow(title: s.overlap, value: t.overlapText(task.whenOverlapping)),
        AppRow(title: s.missed, value: t.missedText(task.whenMissed)),
        AppRow(title: s.timeout, value: t.runTime(task.timeout)),
        if (sandboxed) AppRow(title: s.network, value: hosts.isEmpty ? s.noNetwork : hosts.join(', ')),
        if (task.artifacts.isNotEmpty) AppRow(title: s.artifacts, value: task.artifacts.join(', ')),
        if (task.env.isNotEmpty) AppRow(title: s.environment, value: task.env.keys.join(', ')),
        for (final MapEntry(key: name, value: secret) in task.secrets.entries)
          AppRow(
            title: s.secret(name: name),
            value: switch (storedSecrets.contains(secret.item)
                ? s.stored
                : secretsProblem == null
                ? s.missing
                : t.tasks.check.unknown) {
              final state when secret.env => s.secretState(env: s.alsoEnv, state: state),
              final state => state,
            },
          ),
        if (secretsProblem != null) Note(secretsProblem, color: context.colors.warn),
        if (task.masked) Note(s.masked),
      ],
    );
  }
}

/// The way back to the list of tasks.
class BackToTasks extends StatelessWidget {
  /// Creates the link with [label].
  const BackToTasks(this.label, {super.key});

  /// Its words.
  final String label;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: context.read<ShellModel>().backToTasks,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.accentText,
      textStyle: Theme.of(context).textTheme.labelLarge,
      padding: EdgeInsets.zero,
      minimumSize: const Size(24, 24),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    child: Text(label),
  );
}

class _LogCard extends StatelessWidget {
  const _LogCard(this.run, this.log, {required this.widthClass});

  final TaskRunRecord run;
  final TaskLogReply log;
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.log;
    final live = run.isRunning;
    final waitsFor = run.isWaiting ? run.waitingFor : null;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      trailing: waitsFor != null
          ? RunStateBadge(run)
          : live
          ? AppBadge('● ${t.live}', color: context.colors.ok)
          : AppBadge(t.finished),
      children: [
        if (log.lines.isNotEmpty)
          CodeBox(log.lines.join('\n'), maxHeight: 360, followEnd: true)
        else
          Note(
            // A run may wait for its image before it prints anything.
            live ? context.t.pipeline.noOutput : (run.reason == null ? t.none : context.t.runMessage(run)),
          ),
        if (waitsFor != null) Note(context.t.tasks.running.slot(reason: waitsFor)),
        if (log.truncated && !live) Note(t.newest),
      ],
    );
  }
}
