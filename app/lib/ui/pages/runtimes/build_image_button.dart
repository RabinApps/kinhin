import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/job_places.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/app_dialog.dart';
import '../../components/basics.dart';
import '../../components/run_action.dart';

/// Builds an image. When it is there already, it asks first, because that replaces it. The build is a job; a `JobPanel`
/// with [JobPlaces.image] shows it.
class BuildImageButton extends StatelessWidget {
  /// Creates the button for [runtime]'s [image].
  const BuildImageButton(
    this.runtime,
    this.image, {
    super.key,
    required this.label,
    required this.built,
    required this.title,
    required this.message,
    required this.confirm,
  });

  /// Whose image.
  final RuntimeId runtime;

  /// Its name in the file.
  final String image;

  /// The words on the button.
  final String label;

  /// Whether the image is there.
  final bool built;

  /// The question.
  final String title;

  /// What a build means for the image that is there.
  final String message;

  /// The answer that goes on.
  final String confirm;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RuntimesController>();
    return AppButton(
      label,
      semanticLabel: context.t.common.about(action: label, name: image),
      small: true,
      onPressed: controller.canAct && controller.canBuild && !controller.busy
          ? () async {
              if (built && !await confirmDanger(context, title: title, message: message, confirm: confirm)) return;
              if (!context.mounted) return;
              await runAction(
                context,
                () => controller.buildImage(runtime, image),
                failureTitle: context.t.runtimesPage.image.startFailed,
              );
            }
          : null,
    );
  }
}
