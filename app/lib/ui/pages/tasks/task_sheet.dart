import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../models/task_draft.dart';
import '../../../models/task_template.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../schema/host_info.dart';
import '../../../schema/tasks.dart';
import '../../../state/isolation_controller.dart';
import '../../../state/shell_model.dart';
import '../../../state/task_form_controller.dart';
import '../../../state/tasks_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_dialog.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/live.dart';
import '../../components/on_mac.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../isolation/sandbox_users_cards.dart';
import 'check_report.dart';
import 'task_rows.dart';
import 'task_source.dart';
import 'task_text.dart';
import 'template_fields.dart';

/// Opens the form of a new task, which a [template] fills in, or of a change to [task] as the config with [revision] had
/// it, on the machine with [host]. A changed task stays open, also under a new name.
Future<void> showTaskSheet(
  BuildContext context, {
  required HostInfo host,
  ConfiguredTask? task,
  String? revision,
  TaskTemplate? template,
}) => showSheet<void>(context, (context) => _TaskSheet(host: host, task: task, revision: revision, template: template));

class _TaskSheet extends StatefulWidget {
  const _TaskSheet({required this.host, this.task, this.revision, this.template});

  final HostInfo host;
  final ConfiguredTask? task;
  final String? revision;
  final TaskTemplate? template;

  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  late final TasksController _tasks = context.read<TasksController>();
  late final TaskFormController _form = _tasks.form(
    host: widget.host,
    task: widget.task,
    revision: widget.revision,
    template: widget.template,
  );

  static const _scroll = Duration(milliseconds: 150);

  /// The fields that say themselves what they lack, and the first reason under the form.
  final _fields = GlobalKey();
  final _reason = GlobalKey();

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  /// Scrolls to what keeps the form from being saved: the Save button is always in view, and the reason may not be.
  void _showProblem() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final reason = _reason.currentContext ?? _fields.currentContext;
    if (reason != null) unawaited(Scrollable.ensureVisible(reason, alignment: 0.5, duration: _scroll));
  });

  /// Closes the form, which stops its check. It asks first: nobody closes a run that does something by accident.
  Future<void> _close(bool isClosed, Object? _) async {
    if (isClosed) return;
    final t = context.t.tasks.check.close;
    final sure = await confirmDanger(context, title: t.title, message: t.message, confirm: t.confirm);
    if (sure && mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    final name = _form.draft.name.trim();
    final shell = context.read<ShellModel>();
    if (!await _form.save()) return _showProblem();
    // The list has to know the task before it can be open.
    await _tasks.refresh();
    if (!mounted) return;
    Navigator.pop(context);
    if (widget.task != null) shell.showTask(name);
    // A task from the gallery is in the list now.
    if (widget.template != null) shell.backToTasks();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _form,
    builder: (context, _) {
      final t = context.t;
      final draft = _form.draft;
      final free = _form.isFree;
      final reasons = [
        for (final problem in _form.problems) ?_problemText(t, problem),
        if (_form.saveFailure case final failure?)
          failure is ConfigChanged ? t.tasks.form.problems.changed : t.failureReason(failure)
        else
          ?_form.refusal,
      ];
      final (canAnalyze, canCheck) = context.select((TasksController tasks) => (tasks.canAnalyze, tasks.canCheck));
      final sheet = AppSheet(
        title: widget.task == null ? t.tasks.form.newTitle : t.tasks.form.editTitle(name: widget.task!.name),
        maxWidth: 640,
        actions: [
          AppButton(t.common.cancel, onPressed: _form.isSaving ? null : () => Navigator.maybePop(context)),
          AppButton(
            widget.task == null ? t.tasks.form.add : t.common.save,
            kind: ButtonKind.primary,
            onPressed: free ? _save : null,
          ),
        ],
        children: [
          if (_form.template case final template?) TemplateFields(_form, template),
          TaskSource(_form, enabled: canAnalyze),
          FormHeading(t.tasks.form.task),
          if (draft.original?.masked ?? false) FormHelp(t.tasks.form.masked),
          _name(context),
          ..._schedule(context),
          ..._limits(context),
          ..._isolation(context),
          EnvironmentRows(_form),
          SecretRows(_form),
          if (reasons.isNotEmpty)
            Column(
              key: _reason,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [for (final reason in reasons) FormError(reason)],
            ),
          if (_form.preview?.placeProblem case final problem? when _form.saveFailure == null && _form.refusal == null)
            Note(t.tasks.form.cannotRunHere(reason: problem), color: context.colors.warn),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FormHeading(t.tasks.check.title, help: t.tasks.form.checkSubtitle),
              CheckResult(
                _form.checker,
                never: canCheck ? t.tasks.form.checkNever : t.tasks.check.needsNewer,
                isCurrent: _form.checkIsCurrent,
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              t.tasks.check.button,
              onPressed: canCheck && free && (draft.mode != TaskMode.none || draft.consent) ? _form.check : null,
            ),
          ),
        ],
      );
      return PopScope(canPop: !_form.checker.isRunning, onPopInvokedWithResult: _close, child: sheet);
    },
  );

  /// The problems that no field shows.
  static String? _problemText(Translations t, DraftProblem problem) => switch (problem) {
    DraftProblem.noName || DraftProblem.noCommand || DraftProblem.noInterval => null,
    DraftProblem.envWithoutName => t.tasks.form.problems.envWithoutName,
    DraftProblem.secretWithoutName => t.tasks.form.problems.secretWithoutName,
    DraftProblem.noConsent => t.tasks.form.problems.noConsent,
  };

  Widget _name(BuildContext context) {
    final t = context.t.tasks.form;
    final draft = _form.draft;
    return FieldGrid(
      key: _fields,
      minWidth: 240,
      children: [
        AppTextField(
          label: t.name,
          value: draft.name,
          onChanged: (text) => _form.change((draft) => draft.name = text),
          error: _form.problems.contains(DraftProblem.noName) ? t.problems.noName : null,
        ),
        AppTextField(
          label: t.command,
          value: draft.command,
          mono: true,
          // A script needs room, and a command does not.
          lines: '\n'.allMatches(draft.command).length.clamp(0, 7) + 1,
          onChanged: (text) => _form.change((draft) => draft.command = text),
          error: _form.problems.contains(DraftProblem.noCommand) ? t.problems.noCommand : null,
        ),
      ],
    );
  }

  List<Widget> _schedule(BuildContext context) {
    final t = context.t.tasks.form;
    final draft = _form.draft;
    final zones = context.select((TasksController tasks) => tasks.value?.timeZones) ?? const [];
    final runs = _form.preview?.nextRuns ?? const [];
    final now = DateTime.now();
    return [
      FieldGrid(
        minWidth: 240,
        children: [
          AppSelect(
            label: t.schedule,
            value: draft.schedule,
            options: {
              for (final preset in SchedulePreset.values)
                preset: switch (preset) {
                  SchedulePreset.cron => t.cronExpression,
                  SchedulePreset.every => t.everyInterval,
                  SchedulePreset.byHand => t.byHand,
                  _ => context.t.cronText(preset.expression!),
                },
            },
            onChanged: (preset) => _form.change((draft) => draft.schedule = preset),
          ),
          if (draft.schedule == SchedulePreset.cron)
            AppTextField(
              label: t.cronExpression,
              value: draft.cron,
              mono: true,
              onChanged: (text) => _form.change((draft) => draft.cron = text),
            ),
          if (draft.schedule == SchedulePreset.every)
            AppTextField(
              label: t.interval,
              value: draft.every,
              onChanged: (text) => _form.change((draft) => draft.every = text),
              error: _form.problems.contains(DraftProblem.noInterval) ? t.problems.noInterval : null,
            ),
          if (draft.usesTimeZone)
            AppSelect(
              label: t.timeZone,
              value: draft.timeZone,
              options: {for (final zone in zones) zone: zone},
              onChanged: (zone) => _form.change((draft) => draft.timeZone = zone),
            ),
        ],
      ),
      if (runs.isNotEmpty)
        FormHelp(t.next(times: runs.map((time) => context.dayAndTime(time.local, now: now)).join(' · '))),
    ];
  }

  List<Widget> _limits(BuildContext context) {
    final t = context.t.tasks.form;
    final draft = _form.draft;
    return [
      if (draft.schedule != SchedulePreset.byHand)
        FieldGrid(
          minWidth: 240,
          children: [
            Labelled(
              label: t.overlap,
              child: AppSegments(
                value: draft.concurrency,
                options: {
                  ConfigTaskConcurrency.forbid: t.overlapSkip,
                  ConfigTaskConcurrency.queue: t.overlapQueue,
                  ConfigTaskConcurrency.allow: t.overlapAllow,
                },
                onChanged: (value) => _form.change((draft) => draft.concurrency = value),
              ),
            ),
            Labelled(
              label: widget.host.system == HostSystem.macos ? t.missedMac : t.missed,
              child: AppSegments(
                value: draft.missed,
                options: {
                  ConfigTaskMissed.skip: t.overlapSkip,
                  ConfigTaskMissed.runOnce: context.t.tasks.whenMissed.runOnce,
                },
                onChanged: (value) => _form.change((draft) => draft.missed = value),
              ),
            ),
          ],
        ),
      Wrap(
        spacing: 24,
        runSpacing: 12,
        children: [
          AppStepper(
            label: t.timeout,
            // Seconds count as a started minute.
            value: (draft.timeout.inSeconds / 60).ceil(),
            min: 1,
            max: 10080,
            step: 5,
            onChanged: (minutes) => _form.change((draft) => draft.timeout = Duration(minutes: minutes)),
          ),
          AppStepper(
            label: t.retries,
            value: draft.retries,
            max: 10,
            onChanged: (retries) => _form.change((draft) => draft.retries = retries),
          ),
        ],
      ),
    ];
  }

  List<Widget> _isolation(BuildContext context) {
    final t = context.t.tasks.form;
    final draft = _form.draft;
    final host = widget.host;
    final modes = TaskMode.of(host);
    return [
      Labelled(
        label: t.isolation,
        child: AppSegments(
          value: draft.mode,
          options: {for (final mode in modes) mode: context.t.modeWord(mode)},
          onChanged: (mode) => _form.change((draft) => draft.mode = mode),
        ),
      ),
      ...switch (draft.mode) {
        TaskMode.none => [
          AppBanner(
            host.system == HostSystem.macos ? t.noneWarning : t.noneWarningOther,
            widthClass: WidthClass.of(MediaQuery.sizeOf(context).width),
            color: context.colors.warn,
          ),
          AppCheckbox(
            t.consent,
            value: draft.consent,
            onChanged: (consent) => _form.change((draft) => draft.consent = consent),
          ),
        ],
        TaskMode.virtualMachine => [
          FieldGrid(
            minWidth: 240,
            children: [
              Labelled(
                label: t.runtime,
                child: AppSegments(
                  value: draft.vmRuntime,
                  options: {
                    for (final runtime in TaskMode.vmRuntimes(host))
                      runtime: runtime == ConfigTaskRuntime.tart ? t.tart : t.container,
                  },
                  onChanged: (runtime) => _form.change((draft) => draft.vmRuntime = runtime),
                ),
              ),
              _image(context),
            ],
          ),
          FormHelp(t.vmHelp),
        ],
        TaskMode.docker => [_image(context), FormHelp(context.onMac ? t.dockerHelp : t.dockerHelpMachine)],
        TaskMode.sandboxed => [
          FieldGrid(
            minWidth: 240,
            children: [
              Labelled(
                label: t.profile,
                child: AppSegments(
                  value: draft.profile,
                  options: {
                    ConfigTaskProfile.generic: t.generic,
                    ConfigTaskProfile.node: t.node,
                    if (host.system == HostSystem.macos) ConfigTaskProfile.xcode: t.xcode,
                  },
                  onChanged: (profile) => _form.change((draft) => draft.profile = profile),
                ),
              ),
              AppTextField(
                label: t.network,
                value: draft.network,
                onChanged: (text) => _form.change((draft) => draft.network = text),
              ),
            ],
          ),
          AppCheckbox(
            t.inspect,
            detail: draft.canInspectTls ? t.inspectHelp : t.inspectNeedsHost,
            value: draft.inspectTls && draft.canInspectTls,
            onChanged: draft.canInspectTls ? (inspect) => _form.change((draft) => draft.inspectTls = inspect) : null,
          ),
          FormHelp(draft.hasSandboxUser ? t.sandboxUserHelp : t.sandboxYouHelp),
          if (draft.hasSandboxUser) const _SandboxUsers(),
        ],
      },
    ];
  }

  Widget _image(BuildContext context) => AppTextField(
    label: context.t.tasks.form.image,
    value: _form.draft.image,
    mono: true,
    onChanged: (text) => _form.change((draft) => draft.image = text),
  );
}

/// Whether the macOS users are there that this task runs as; without them the daemon refuses it.
class _SandboxUsers extends StatelessWidget {
  const _SandboxUsers();

  @override
  Widget build(BuildContext context) => WhileShown(
    controllers: [context.read<IsolationController>()],
    child: Builder(
      builder: (context) {
        final t = context.t.isolation.users;
        final isolation = context.watch<IsolationController>();
        // What it said before it stopped answering may no longer be so.
        final users = isolation.failure == null ? isolation.value?.users : null;
        return switch (users?.state) {
          null when isolation.value == null && isolation.failure == null => FormHelp(t.checking),
          // Only a Mac has them, and the answer says so.
          null when isolation.failure == null && !context.onMac => const SizedBox.shrink(),
          null => Note(t.unknown.withoutTicks, color: context.colors.warn),
          SandboxUsersState.ready => Text(
            t.ready,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(color: context.colors.ok),
          ),
          _ => SandboxUsersNotice(users!, widthClass: WidthClass.of(MediaQuery.sizeOf(context).width)),
        };
      },
    ),
  );
}
