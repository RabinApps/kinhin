import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/background_job.dart';
import '../../../schema/toolchains.dart';
import '../../../state/jobs_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'toolchains_text.dart';

/// The base image of each runtime, with its rebuild. One is rebuilt at a time.
class BaseImagesCard extends StatelessWidget {
  /// Creates the card.
  const BaseImagesCard(this.images, {super.key, required this.widthClass, required this.canRebuild});

  /// The images, one for each runtime that is set up.
  final List<BaseImage> images;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the daemon can be asked for a rebuild.
  final bool canRebuild;

  /// Where the jobs controller keeps the rebuild.
  static const _place = #rebuildBaseImage;

  Future<void> _rebuild(BuildContext context, RuntimeId runtime) async {
    final t = context.t.toolchains.base;
    final jobs = context.read<JobsController>();
    final confirmed = await confirmDanger(
      context,
      title: t.confirmTitle(image: context.t.baseImageName(runtime)),
      message: t.confirmMessage,
      confirm: t.confirm,
      kind: ButtonKind.primary,
    );
    if (!confirmed || !context.mounted) return;
    await runAction(
      context,
      () => jobs.start(_place, JobRequest(JobKind.buildImage, arguments: {'runtime': runtime.raw})),
      failureTitle: t.failed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.toolchains.base;
    final job = context.watch<JobsController>()[_place];
    final busy = job?.isRunning ?? false;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        if (images.isEmpty && canRebuild) Note(t.none),
        for (final image in images)
          AppRow(
            title: context.t.baseImageName(image.runtime),
            lines: [
              if (image.runtime != RuntimeId.tart)
                context.t.toolchains.repos.baseImage(name: image.name ?? t.defaultImage),
            ],
            buttons: [
              AppButton(
                t.rebuild,
                semanticLabel: context.t.common.about(action: t.rebuild, name: context.t.baseImageName(image.runtime)),
                small: true,
                onPressed: canRebuild && !busy ? () => _rebuild(context, image.runtime) : null,
              ),
            ],
          ),
        if (job != null) ...[?_state(context, job), const JobPanel(_place)],
      ],
    );
  }

  /// What the rebuild means for the image. The panel under it says why one failed.
  Widget? _state(BuildContext context, FollowedJob job) {
    final t = context.t.toolchains.base;
    final image = context.t.baseImageName(RuntimeId(job.request.arguments['runtime']! as String));
    return switch (job.state) {
      JobState.running => Note(t.running(image: image)),
      JobState.succeeded => Note(t.succeeded(image: image), color: context.colors.ok),
      JobState.cancelled => Note(t.cancelled, color: context.colors.warn),
      JobState.failed => null,
    };
  }
}
