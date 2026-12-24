import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/task_draft.dart';
import '../../../schema/host_info.dart';
import '../../../state/task_form_controller.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/line_icon.dart';
import '../../components/selectable.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';

/// The title of a part of the form.
class FormHeading extends StatelessWidget {
  /// Creates the title, with an optional line under it.
  const FormHeading(this.title, {super.key, this.help});

  /// The title.
  final String title;

  /// What the part is for.
  final String? help;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: text.labelLarge!.copyWith(fontWeight: FontWeight.w600)),
        ),
        if (help case final help?) FormHelp(help),
      ],
    );
  }
}

/// A line that explains the control over it.
class FormHelp extends StatelessWidget {
  /// Creates the line.
  const FormHelp(this.words, {super.key});

  /// What it says.
  final String words;

  @override
  Widget build(BuildContext context) => Text(words.withoutTicks, style: Theme.of(context).textTheme.bodySmall);
}

/// Why the form cannot be saved.
class FormError extends StatelessWidget {
  /// Creates the message.
  const FormError(this.words, {super.key});

  /// What it says.
  final String words;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Selectable(
      child: Text(words, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: context.colors.error)),
    ),
  );
}

/// The plain variables of a task.
class EnvironmentRows extends StatelessWidget {
  /// Creates the part of [form].
  const EnvironmentRows(this.form, {super.key});

  /// The form.
  final TaskFormController form;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.form;
    return _Part(
      heading: FormHeading(t.environment, help: t.environmentHelp),
      add: t.addVariable,
      onAdd: () => form.change((draft) => draft.envRows.add(EnvRow())),
      rows: [
        for (final row in form.draft.envRows)
          _Row(
            key: ObjectKey(row),
            remove: t.removeVariable,
            onRemove: () => form.change((draft) => draft.envRows.remove(row)),
            fields: [
              (
                3,
                AppTextField(
                  label: '',
                  semanticLabel: t.name,
                  hint: t.name,
                  mono: true,
                  value: row.name,
                  onChanged: (text) => form.change((_) => row.name = text),
                ),
              ),
              (
                5,
                AppTextField(
                  label: '',
                  semanticLabel: t.value,
                  hint: t.value,
                  // Anyone may stand behind the user, and people do put tokens here.
                  secret: true,
                  value: row.value,
                  onChanged: (text) => form.change((_) => row.value = text),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// The secrets of a task. What is typed as a value goes to the daemon with the task and is never shown again.
class SecretRows extends StatelessWidget {
  /// Creates the part of [form].
  const SecretRows(this.form, {super.key});

  /// The form.
  final TaskFormController form;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.form;
    final s = context.t.tasks.settings;
    final draft = form.draft;
    final onMac = draft.host.system == HostSystem.macos;
    final preview = form.preview;
    final item = onMac ? t.item : t.itemOther;
    return _Part(
      heading: FormHeading(t.secrets, help: onMac ? t.secretsHelp : t.secretsHelpOther),
      add: t.addSecret,
      onAdd: () => form.change((draft) => draft.secretRows.add(SecretRow())),
      rows: [
        for (final row in draft.secretRows)
          _Row(
            key: ObjectKey(row),
            remove: t.removeSecret,
            onRemove: () => form.change((draft) => draft.secretRows.remove(row)),
            fields: [
              (
                3,
                AppTextField(
                  label: '',
                  semanticLabel: t.name,
                  hint: t.name,
                  mono: true,
                  value: row.name,
                  onChanged: (text) => form.change((_) => row.name = text),
                ),
              ),
              (
                3,
                AppTextField(
                  label: '',
                  semanticLabel: item,
                  hint: row.name.trim().isEmpty ? item : draft.itemOf(row),
                  value: row.item,
                  onChanged: (text) => form.change((_) => row.item = text),
                ),
              ),
              (
                4,
                AppTextField(
                  label: '',
                  semanticLabel: t.value,
                  hint: t.pasteValue,
                  secret: true,
                  value: row.value,
                  // Whether there is a value already, as long as no new one is typed.
                  help: row.name.trim().isEmpty || row.value.isNotEmpty || preview == null
                      ? null
                      : preview.storedSecrets.contains(draft.itemOf(row))
                      ? s.stored
                      : preview.secretsProblem == null
                      ? s.missing
                      : context.t.tasks.check.unknown,
                  onChanged: (text) => form.change((_) => row.value = text),
                ),
              ),
            ],
            under: draft.allowsEnvSecrets
                ? AppCheckbox(t.secretEnv, value: row.env, onChanged: (env) => form.change((_) => row.env = env))
                : null,
          ),
        if (preview?.secretsProblem case final problem?) Note(problem, color: context.colors.warn),
        if (!draft.allowsEnvSecrets)
          FormHelp(switch (draft.mode) {
            _ when !onMac => t.secretEnvOther,
            TaskMode.docker => t.secretEnvDocker,
            TaskMode.none => t.secretEnvNone,
            _ => t.secretEnvOther,
          }),
      ],
    );
  }
}

/// A title, its lines, and the button that adds one.
class _Part extends StatelessWidget {
  const _Part({required this.heading, required this.rows, required this.add, required this.onAdd});

  final Widget heading;
  final List<Widget> rows;
  final String add;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      heading,
      ...rows,
      AppButton(add, small: true, icon: LineIcon.plus, onPressed: onAdd),
    ],
  );
}

/// The fields of one line with their share of it, beside each other where they fit, and the button that removes it.
class _Row extends StatelessWidget {
  const _Row({super.key, required this.fields, required this.remove, required this.onRemove, this.under});

  final List<(int, Widget)> fields;
  final String remove;
  final VoidCallback onRemove;
  final Widget? under;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Two fields always fit. A third needs a wider form, or it goes under them.
            final perLine = constraints.maxWidth < 440 ? 2 : fields.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                for (var start = 0; start < fields.length; start += perLine)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      for (final (share, field) in fields.skip(start).take(perLine))
                        Expanded(flex: share, child: field),
                    ],
                  ),
                ?under,
              ],
            );
          },
        ),
      ),
      IconButton(
        onPressed: onRemove,
        tooltip: remove,
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: const LineIconView(LineIcon.close),
      ),
    ],
  );
}
