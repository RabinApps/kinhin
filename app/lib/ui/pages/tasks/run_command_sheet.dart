import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/task_draft.dart';
import '../../../schema/background_job.dart';
import '../../../schema/host_info.dart';
import '../../../state/jobs_controller.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import 'task_text.dart';

/// Opens the sheet that runs one command on the machine with [host].
Future<void> showRunCommandSheet(BuildContext context, {required HostInfo host}) =>
    showSheet<void>(context, (context) => _RunCommandSheet(host));

class _RunCommandSheet extends StatefulWidget {
  const _RunCommandSheet(this.host);

  final HostInfo host;

  @override
  State<_RunCommandSheet> createState() => _RunCommandSheetState();
}

class _RunCommandSheetState extends State<_RunCommandSheet> {
  /// The key of its job. The command goes on when the sheet closes, and is there again when it opens.
  static const _place = #runCommand;

  static const _timeouts = [5, 15, 30, 60, 180, 360];

  late final List<TaskMode> _modes = [
    for (final mode in TaskMode.of(widget.host))
      if (mode != TaskMode.none) mode,
  ];
  late TaskMode _mode = _modes.contains(TaskMode.sandboxed) ? TaskMode.sandboxed : _modes.first;
  String _command = '';
  int _minutes = 30;

  Future<void> _run() async {
    final jobs = context.read<JobsController>();
    final draft = TaskDraft(host: widget.host, timeZone: 'UTC')..mode = _mode;
    await runAction(
      context,
      () => jobs.start(
        _place,
        JobRequest(
          JobKind.runCommand,
          arguments: {
            'command': _command.trim(),
            'runtime': draft.task.runtime!.raw,
            'isolation': draft.isolation.raw,
            'timeout': '${_minutes}m',
          },
        ),
      ),
      failureTitle: context.t.tasks.failures.command,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.command;
    final job = context.select((JobsController jobs) => jobs[_place]?.state);
    final running = job == JobState.running;
    final canRun = !running && _command.trim().isNotEmpty;
    return AppSheet(
      title: t.title,
      subtitle: t.subtitle,
      maxWidth: 520,
      actions: [
        AppButton(
          job == null ? context.t.common.cancel : context.t.common.close,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(t.run, kind: ButtonKind.primary, onPressed: canRun ? _run : null),
      ],
      children: [
        AppTextField(
          label: t.command,
          value: _command,
          mono: true,
          onChanged: running ? null : (text) => setState(() => _command = text),
          onSubmitted: (_) => canRun ? _run() : null,
        ),
        FieldGrid(
          children: [
            AppSelect(
              label: t.isolation,
              value: _mode,
              options: {for (final mode in _modes) mode: _modeName(context, mode)},
              onChanged: running ? null : (TaskMode mode) => setState(() => _mode = mode),
            ),
            AppSelect(
              label: t.timeout,
              value: _minutes,
              options: {for (final minutes in _timeouts) minutes: context.t.runTime(Duration(minutes: minutes))},
              onChanged: running ? null : (int minutes) => setState(() => _minutes = minutes),
            ),
          ],
        ),
        const JobPanel(_place),
      ],
    );
  }

  String _modeName(BuildContext context, TaskMode mode) {
    final places = context.t.tasks.places;
    if (mode != TaskMode.sandboxed) return context.t.modeWord(mode);
    return widget.host.system == HostSystem.macos ? places.sandboxUser : places.sandboxYou;
  }
}
