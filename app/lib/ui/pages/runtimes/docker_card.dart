import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/capacity_draft.dart';
import '../../../models/runtimes/idle_floors.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/config_file.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../accounts/accounts_words.dart';
import 'capacity_card.dart';
import 'linux_image_box.dart';
import 'runtime_card.dart';
import 'save_settings.dart';

/// Docker's image, architecture and limits.
class DockerLimits extends StatelessWidget {
  /// Creates the settings. The view's settings have a `docker:` section.
  const DockerLimits(this.view, {super.key});

  /// What there is to show.
  final RuntimesView view;

  @override
  Widget build(BuildContext context) {
    final words = context.t.runtimesPage;
    final docker = view.settings.docker!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinuxImageBox(RuntimeId.docker, view, image: docker.image, baseImage: docker.baseImage),
        RowBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DockerArchitecture(docker, enabled: view.enabled),
              const SizedBox(height: 12),
              FieldGrid(
                minWidth: 120,
                children: [
                  CapacityStepper(CapacityField.dockerMaxSlots, label: words.docker.mostAtOnce),
                  CapacityStepper(
                    CapacityField.dockerMinIdle,
                    label: words.idle.keepIdle,
                    help: words.idle.withoutRestart,
                    floors: const {IdleFloor.docker},
                  ),
                ],
              ),
              DockerArchitectureNotes(docker),
            ],
          ),
        ),
      ],
    );
  }
}

/// Whether Docker's containers are emulated here, and what the machine itself is.
({bool emulated, String native, String other}) _architecture(BuildContext context, DockerSettings docker) {
  final native = context.read<Desktop>().architecture;
  return (
    emulated: (docker.architecture ?? native) != native,
    native: native,
    other: native == 'arm64' ? 'amd64' : 'arm64',
  );
}

/// The architecture of Docker's image and jobs.
class DockerArchitecture extends StatelessWidget {
  /// Creates the choice.
  const DockerArchitecture(this.docker, {super.key, required this.enabled});

  /// The settings in the file.
  final DockerSettings docker;

  /// Whether the user can change it.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final words = context.t.runtimesPage.docker;
    final here = _architecture(context, docker);
    return AppSelect<bool>(
      label: words.architecture,
      value: here.emulated,
      options: here.native == 'arm64'
          ? {false: words.native, true: words.emulated}
          : {false: words.nativeAmd64, true: words.emulatedArm64},
      onChanged: enabled
          ? (emulated) => saveSettings(
              context,
              (_) => [
                SetValues({'docker.platform': emulated ? 'linux/${here.other}' : null}),
              ],
            )
          : null,
    );
  }
}

/// What the architecture means: that an emulated one is slower, and that the image must be built again.
class DockerArchitectureNotes extends StatelessWidget {
  /// Creates the lines.
  const DockerArchitectureNotes(this.docker, {super.key});

  /// The settings in the file.
  final DockerSettings docker;

  @override
  Widget build(BuildContext context) {
    final words = context.t.runtimesPage.docker;
    final here = _architecture(context, docker);
    // Rosetta and Apple Silicon are of a Mac with an arm64 processor alone.
    final onAppleSilicon = context.onMac && here.native == 'arm64';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (here.emulated)
          Note(
            onAppleSilicon ? words.emulationNotice : words.emulationNoticeOther(other: here.other, native: here.native),
          ),
        Note(words.rebuildAfter),
      ],
    );
  }
}
