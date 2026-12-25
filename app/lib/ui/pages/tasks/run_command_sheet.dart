import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/background_job.dart';
import '../../../state/job_places.dart';
import '../../../state/jobs_controller.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import 'task_text.dart';

/// Opens the sheet that runs one command in a sandbox.
Future<void> showRunCommandSheet(BuildContext context) => showSheet<void>(context, (_) => const _RunCommandSheet());

class _RunCommandSheet extends StatefulWidget {
  const _RunCommandSheet();

  @override
  State<_RunCommandSheet> createState() => _RunCommandSheetState();
}

class _RunCommandSheetState extends State<_RunCommandSheet> {
  static const _timeouts = [5, 15, 30, 60, 180, 360];

  String _command = '';
  int _minutes = 30;

  @override
  void initState() {
    super.initState();
    // A command can go on that the app started before it was opened again.
    unawaited(context.read<JobsController>().look(JobPlaces.of));
  }

  Future<void> _run() async {
    final jobs = context.read<JobsController>();
    await runAction(
      context,
      () => jobs.start(
        JobPlaces.command,
        JobRequest(
          JobKind.runCommand,
          arguments: {
            // The daemon starts a program, and what people type here is for a shell.
            'arguments': ['/bin/sh', '-c', _command.trim()],
            'timeoutSeconds': _minutes * 60,
          },
        ),
      ),
      failureTitle: context.t.tasks.failures.command,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.command;
    final job = context.select((JobsController jobs) => jobs[JobPlaces.command]?.state);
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
        AppSelect(
          label: t.timeout,
          value: _minutes,
          options: {for (final minutes in _timeouts) minutes: context.t.runTime(Duration(minutes: minutes))},
          onChanged: running ? null : (int minutes) => setState(() => _minutes = minutes),
        ),
        const JobPanel(JobPlaces.command),
      ],
    );
  }
}
