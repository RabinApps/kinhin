import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/base_images.dart';
import '../../../schema/config_file.dart';
import '../../../state/job_places.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/job_panel.dart';
import '../../components/terminal_command.dart';
import 'base_image_field.dart';
import 'build_image_button.dart';
import 'runtime_card.dart';
import 'save_settings.dart';
import 'setting_box.dart';

/// What the Linux image of Apple container or Docker is built on.
class LinuxBaseImage extends StatelessWidget {
  /// Creates the field for [runtime], where the file says [baseImage].
  const LinuxBaseImage(this.runtime, this.baseImage, {super.key, this.label = '', required this.enabled});

  /// Whose image.
  final RuntimeId runtime;

  /// What the file says; null for the usual one.
  final String? baseImage;

  /// The label over it.
  final String label;

  /// Whether the user can change it.
  final bool enabled;

  @override
  Widget build(BuildContext context) => BaseImageField(
    label: label,
    catalog: ImageCatalog.linuxContainer,
    value: baseImage,
    savedNote: context.t.runtimesPage.image.saved,
    onChanged: enabled
        ? (reference) => saveSettings(
            context,
            (_) => [
              SetValues({runtime == RuntimeId.docker ? 'docker.base_image' : 'container.base_image': reference}),
            ],
          )
        : null,
  );
}

/// The Linux image of Apple container or Docker: what it is built on, and its build.
class LinuxImageBox extends StatelessWidget {
  /// Creates the box for [runtime].
  const LinuxImageBox(this.runtime, this.view, {super.key, required this.image, required this.baseImage});

  /// Whose image.
  final RuntimeId runtime;

  /// What there is to show.
  final RuntimesView view;

  /// Its name in the file.
  final String image;

  /// What it is built on; null for the usual one.
  final String? baseImage;

  @override
  Widget build(BuildContext context) {
    final words = context.t.runtimesPage;
    final tool = view.status?.tools[runtime];
    final installed = tool?.installed ?? false;
    final canBuild = context.select((RuntimesController runtimes) => runtimes.canBuild);
    final built = tool?.status.builtImages?.contains(image) ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingBox(
          title: words.image.base,
          buttons: [
            if (installed && canBuild)
              BuildImageButton(
                runtime,
                image,
                label: built ? words.image.rebuild : words.image.build,
                built: built,
                title: words.rebuild.linuxTitle,
                message: words.rebuild.linuxMessage,
                confirm: words.rebuild.linuxConfirm,
              ),
          ],
          children: [
            LinuxBaseImage(runtime, baseImage, enabled: view.enabled),
            if (view.settings.docker case final docker? when runtime == RuntimeId.docker && installed && !canBuild)
              TerminalCommand(docker.imageCommand, why: words.image.byHand, name: image),
          ],
        ),
        JobPanel(JobPlaces.image(runtime, image)),
      ],
    );
  }
}
