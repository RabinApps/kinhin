import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../schema/host_info.dart';
import '../../../state/task_form_controller.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';
import 'task_rows.dart';
import 'task_text.dart';

/// The file or folder that fills the form in, and what the daemon found there.
class TaskSource extends StatelessWidget {
  /// Creates the part of [form].
  const TaskSource(this.form, {super.key, required this.enabled});

  /// The form.
  final TaskFormController form;

  /// Whether the daemon can read one.
  final bool enabled;

  Future<void> _choose(Future<String?> Function() dialog) async {
    final path = await dialog();
    // The sheet may be gone by the time that the system's dialog closes; then nobody waits for an answer.
    if (path != null && !form.isDisposed) await form.analyze(path);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.form.source;
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final desktop = context.read<Desktop>();
    final style = MenuItemButton.styleFrom(textStyle: text.bodyMedium, foregroundColor: colors.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormHeading(t.title),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // The system's dialogs choose either files or folders, so the button asks which.
            MenuAnchor(
              style: MenuStyle(
                backgroundColor: WidgetStatePropertyAll(colors.surface),
                surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
              ),
              menuChildren: [
                MenuItemButton(onPressed: () => _choose(desktop.chooseFile), style: style, child: Text(t.file)),
                MenuItemButton(onPressed: () => _choose(desktop.chooseFolder), style: style, child: Text(t.folder)),
              ],
              builder: (context, menu, _) => AppButton(
                t.choose,
                onPressed: enabled && form.isFree ? () => menu.isOpen ? menu.close() : menu.open() : null,
              ),
            ),
            if (form.source case final source?) Text(source, style: text.bodySmall),
          ],
        ),
        Note(switch (form.draft.host.system) {
          _ when !enabled => t.needsNewer,
          HostSystem.macos => t.help,
          _ => t.helpOther,
        }),
        if (form.isAnalyzing)
          Semantics(liveRegion: true, child: Note(t.reading))
        else if (form.analysisFailure case final failure?)
          Note(context.t.failureReason(failure), color: colors.error)
        else if (form.analysis case final analysis?) ...[
          if (analysis.languages.isNotEmpty) AppRow(title: t.language, value: analysis.languages.join(', ')),
          for (final tool in analysis.tools)
            AppRow(title: tool.command, lines: [_origin(context, tool)], value: tool.verify),
          if (analysis.tools.isEmpty) Note(t.noTools),
          for (final warning in context.t.analysisWarnings(analysis, form.draft.host.system))
            Note(warning, color: colors.warn),
        ],
        if (form.draft.overwritten case final fields when fields.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Semantics(
                liveRegion: true,
                child: Note(t.replaced(fields: fields.map(context.t.proposedField).join(', ')), color: colors.warn),
              ),
              AppButton(
                t.putBack,
                small: true,
                onPressed: form.isFree ? () => form.change((draft) => draft.restore()) : null,
              ),
            ],
          ),
      ],
    );
  }

  /// Where the need for [tool] comes from, after what installs it.
  static String _origin(BuildContext context, TaskAnalyzeReplyTool tool) {
    final t = context.t.tasks.form.source;
    final source = switch (tool.calledAs) {
      final command? => t.called(command: command),
      null => t.detected,
    };
    return switch (tool.spec) {
      final spec? => t.origin(spec: spec, source: source),
      null => source,
    };
  }
}
