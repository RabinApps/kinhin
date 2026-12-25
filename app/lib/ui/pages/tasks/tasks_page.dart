import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/task_template.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/background_job.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/jobs_controller.dart';
import '../../../state/shell_model.dart';
import '../../../state/task_detail_controller.dart';
import '../../../state/tasks_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/daemon_banners.dart';
import '../../components/live.dart';
import '../../components/on_mac.dart';
import '../../components/open_target.dart';
import '../../components/page_layout.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'run_command_sheet.dart';
import 'task_card.dart';
import 'task_detail_view.dart';
import 'task_gallery.dart';
import 'task_list_cards.dart';
import 'task_sheet.dart';

/// The tasks: the list, and the task that is open in its place, or beside it from Wide up.
class TasksPage extends StatefulWidget {
  /// Creates the page.
  const TasksPage({super.key, required this.widthClass, this.now = DateTime.now});

  /// The window's class.
  final WidthClass widthClass;

  /// The clock that the times count from.
  final DateTime Function() now;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  late final TasksController _tasks = context.read<TasksController>();
  late final ShellModel _shell = context.read<ShellModel>();

  /// The controller of the open task. It is here, over the layouts, so that a resize keeps what it knows.
  TaskDetailController? _open;

  @override
  void initState() {
    super.initState();
    _tasks.addListener(_closeIfGone);
    _shell.addListener(_follow);
    _follow();
  }

  /// Opens the task that the shell says is open.
  void _follow() {
    final name = _shell.openTask;
    if (name == _open?.name) return;
    final old = _open;
    setState(() => _open = name == null ? null : _tasks.open(name));
    // The page still listens to it until it is built again.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// A task that someone took out of the settings has no page.
  void _closeIfGone() {
    final (name, list) = (_shell.openTask, _tasks.value);
    if (name != null && list != null && !list.tasks.any((it) => it.task.name == name)) _shell.backToTasks();
  }

  @override
  void dispose() {
    _tasks.removeListener(_closeIfGone);
    _shell.removeListener(_follow);
    _open?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    final widthClass = widget.widthClass;
    final split = widthClass.index >= WidthClass.wide.index;
    final detail = open == null
        ? null
        : ChangeNotifierProvider.value(
            // Another task starts at the top.
            key: ValueKey(open.name),
            value: open,
            child: WhileShown(
              controllers: [open],
              child: TaskDetailView(widthClass: widthClass, beside: split, now: widget.now),
            ),
          );
    return WhileShown(
      controllers: [_tasks, context.read<ConfigController>()],
      child: context.select((ShellModel shell) => shell.galleryOpen)
          ? TaskGallery(widthClass: widthClass)
          : detail != null && !split
          ? detail
          : _list(context, split: split, detail: detail),
    );
  }

  Widget _list(BuildContext context, {required bool split, Widget? detail}) {
    final t = context.t.tasks;
    final tasks = context.watch<TasksController>();
    final widthClass = widget.widthClass;
    final list = tasks.value;
    final stopped = tasks.failure is DaemonNotRunning;
    final host = context.select((HostController host) => host.value);
    final actions = [
      if (list != null && host != null && !stopped) ...[
        if (tasks.canSave)
          AppButton(
            t.newTask,
            kind: ButtonKind.primary,
            onPressed: () => showTaskSheet(context, host: host),
          )
        else
          const EditTasksButton(kind: ButtonKind.primary),
        if (context.read<JobsController>().canStart(JobKind.runCommand))
          AppButton(t.runCommand, onPressed: () => showRunCommandSheet(context, host: host)),
        if (tasks.canSave && TaskTemplate.of(host).isNotEmpty)
          AppButton(t.gallery.button, onPressed: _shell.showGallery),
      ],
    ];
    final banners = _banners(
      context,
      tasks,
      // Beside the open task there is no room for a button next to large text.
      widthClass: split && MediaQuery.textScalerOf(context).scale(13) > 17 ? WidthClass.narrow : widthClass,
      stopped: stopped,
    );
    final cards = [
      if (stopped)
        PlainCard(
          widthClass: widthClass,
          child: Text(t.readOnly, style: Theme.of(context).textTheme.bodySmall),
        )
      else if (list != null && list.tasks.isEmpty)
        AppCard(
          widthClass: widthClass,
          title: t.empty.title,
          subtitle: context.onMac ? t.empty.text : t.empty.textMachine,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(spacing: 8, runSpacing: 8, children: actions),
            ),
          ],
        )
      else if (list != null) ...[
        TaskTiles(list, widthClass: widthClass, now: widget.now()),
        TaskListCard(list, widthClass: widthClass, now: widget.now(), openTask: _open?.name),
      ],
    ];
    // What the daemon said last stays on screen, greyed, while it does not answer.
    final shown = [for (final card in cards) Opacity(opacity: tasks.failure == null || stopped ? 1 : 0.5, child: card)];
    if (!split) {
      return PageLayout(
        widthClass: widthClass,
        title: context.t.sections.tasks,
        subtitle: t.subtitle,
        actions: actions,
        banners: banners,
        columns: [shown],
      );
    }
    return PageLayout(
      widthClass: widthClass,
      title: context.t.sections.tasks,
      subtitle: t.subtitle,
      actions: actions,
      body: LayoutBuilder(
        builder: (context, constraints) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            SizedBox(
              width: (constraints.maxWidth * 0.42).clamp(0, 560),
              child: SingleChildScrollView(
                key: const PageStorageKey('tasks'),
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [...banners, ...shown],
                ),
              ),
            ),
            Expanded(
              child:
                  detail ??
                  Center(
                    child: Text(
                      t.select,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.textMuted),
                    ),
                  ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _banners(
    BuildContext context,
    TasksController tasks, {
    required WidthClass widthClass,
    required bool stopped,
  }) {
    final t = context.t.tasks;
    final colors = context.colors;
    final config = context.select((ConfigController config) => config.value);
    if (stopped) {
      return [
        notRespondingBanner(
          context,
          tasks.failure!,
          widthClass: widthClass,
          message: t.stopped,
          otherwise: AppButton(
            t.openDaemonSettings,
            small: true,
            onPressed: () => context.read<ShellModel>().select(Section.settings),
          ),
        ),
      ];
    }
    return [
      // It answers, but no config with tasks ever loaded. An empty list would hide that.
      if (tasks.failure case DaemonRefused(:final message))
        // The banner below has the reason already.
        if (config?.problem == null)
          AppBanner(message, widthClass: widthClass, color: colors.error)
        else
          ...const <Widget>[]
      else
        ...connectionBanners(context, [tasks], widthClass: widthClass),
      if (tasks.value != null && tasks.failure == null && !tasks.canSave)
        AppBanner(t.needsNewer, widthClass: widthClass, color: colors.accentText),
      if (config?.problem case final problem?)
        AppBanner(
          problem,
          widthClass: widthClass,
          color: colors.error,
          action: AppButton(t.openConfig, small: true, onPressed: () => openFileAt(context, config!.path)),
        ),
      if (tasks.value?.missedRun case final run?)
        AppBanner(
          run.trigger == TaskRunRecordTrigger.catchUp ? t.caughtUp(name: run.task) : t.missedRun(name: run.task),
          widthClass: widthClass,
          color: colors.warn,
          action: AppButton(t.seeRun, small: true, onPressed: () => _seeRun(run)),
        ),
    ];
  }

  void _seeRun(TaskRunRecord run) {
    _shell.showTask(run.task);
    _open!.show(run.id).ignore();
  }
}
