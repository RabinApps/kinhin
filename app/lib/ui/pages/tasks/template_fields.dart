import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/task_template.dart';
import '../../../state/task_form_controller.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import 'task_rows.dart';
import 'task_text.dart';

/// What a template of the gallery asks for. Each change fills in the rest of the form anew.
class TemplateFields extends StatelessWidget {
  /// Creates the part of [form] for its [template].
  const TemplateFields(this.form, this.template, {super.key});

  /// The form.
  final TaskFormController form;

  /// The template it was started from.
  final TaskTemplate template;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final system = form.draft.host.system;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        FormHeading(t.tasks.gallery.from(name: t.templateName(template)), help: t.templatePurpose(template, system)),
        FieldGrid(
          minWidth: 240,
          children: [
            for (final field in template.fields)
              if (field == TemplateField.level)
                Labelled(
                  label: t.templateField(field, system),
                  child: AppSegments(
                    value: form.templateValue(field),
                    options: Map.fromIterables(TemplateField.levels, [
                      t.tasks.gallery.levels.moderate,
                      t.tasks.gallery.levels.high,
                      t.tasks.gallery.levels.critical,
                    ]),
                    onChanged: (level) => form.changeTemplate(field, level),
                  ),
                )
              else
                AppTextField(
                  label: t.templateField(field, system),
                  value: form.templateValue(field),
                  onChanged: (text) => form.changeTemplate(field, text.trim()),
                  error: form.isWrong(field) ? t.templateProblem(field) : null,
                ),
          ],
        ),
      ],
    );
  }
}
