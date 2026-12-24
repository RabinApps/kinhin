import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/task_template.dart';
import '../../../schema/host_info.dart';
import '../../../state/host_controller.dart';
import '../../../state/tasks_controller.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/live.dart';
import '../../components/page_layout.dart';
import '../../theme/width_class.dart';
import 'task_detail_view.dart';
import 'task_sheet.dart';
import 'task_text.dart';

/// The ready-made tasks. Customizing one opens the New Task form, and nothing is added before its Add Task.
class TaskGallery extends StatelessWidget {
  /// Creates the page.
  const TaskGallery({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.tasks.gallery;
    final host = context.select((HostController host) => host.value);
    final tasks = context.watch<TasksController>();
    final cards = [
      if (host != null)
        for (final template in TaskTemplate.of(host))
          _TemplateCard(
            template,
            host: host,
            widthClass: widthClass,
            // Without the list a name that is taken could not be told.
            enabled: tasks.failure == null && tasks.value != null,
          ),
    ];
    final columns = switch (widthClass) {
      WidthClass.narrow || WidthClass.compact => 1,
      WidthClass.regular || WidthClass.wide => 2,
      WidthClass.extraWide => 3,
    };
    return PageLayout(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      banners: [
        // In Narrow the header has the way back.
        if (!widthClass.isNarrow) Align(alignment: AlignmentDirectional.centerStart, child: BackToTasks(t.back)),
        ...connectionBanners(context, [tasks], widthClass: widthClass),
      ],
      columns: [
        for (var column = 0; column < columns; column++)
          [for (var index = column; index < cards.length; index += columns) cards[index]],
      ],
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard(this.template, {required this.host, required this.widthClass, required this.enabled});

  final TaskTemplate template;
  final HostInfo host;
  final WidthClass widthClass;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final schedule = switch (template.task(template.initialValues, timeZone: '').schedule) {
      ConfiguredTaskSchedule(:final cron?) => t.cronText(cron),
      _ => t.tasks.schedule.byHand,
    };
    return AppCard(
      widthClass: widthClass,
      title: t.templateName(template),
      children: [
        Note(t.templatePurpose(template, host.system)),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Wrap(spacing: 6, runSpacing: 4, children: [AppBadge(t.tasks.places.sandboxed), AppBadge(schedule)]),
              AppButton(
                t.tasks.gallery.customize,
                semanticLabel: t.common.about(action: t.tasks.gallery.customize, name: t.templateName(template)),
                kind: ButtonKind.primary,
                onPressed: enabled ? () => showTaskSheet(context, host: host, template: template) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
