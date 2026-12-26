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
import '../../components/on_mac.dart';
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

/// What Docker's containers run on.
enum _Target { native, emulated, windows }

/// What Docker's containers run on here, and what the machine itself is.
({_Target target, String native, String other}) _architecture(BuildContext context, DockerSettings docker) {
  final native = context.read<Desktop>().architecture;
  final isNative = (docker.architecture ?? native) == native;
  return (
    target: docker.isWindows
        ? _Target.windows
        : isNative
        ? _Target.native
        : _Target.emulated,
    native: native,
    other: native == 'arm64' ? 'amd64' : 'arm64',
  );
}

/// The architecture of Docker's image and jobs, and on a Windows PC their system.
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
    // Docker has no Windows containers on arm64. A file that asks for them elsewhere still shows them.
    final onWindows = context.onWindows;
    final hasWindows = docker.isWindows || (onWindows && here.native == 'amd64');
    return AppSelect<_Target>(
      label: hasWindows ? words.platform : words.architecture,
      value: here.target,
      options: {
        _Target.native: here.native == 'arm64' ? words.native : words.nativeAmd64,
        _Target.emulated: here.native == 'arm64' ? words.emulated : words.emulatedArm64,
        if (hasWindows) _Target.windows: words.windows,
      },
      onChanged: enabled
          ? (target) => saveSettings(context, (now) {
              final platform = switch (target) {
                _Target.native => null,
                _Target.emulated => 'linux/${here.other}',
                _Target.windows => windowsPlatform,
              };
              return [SetValues((now.docker ?? docker).onPlatform(platform))];
            })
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
        if (here.target == _Target.windows) Note(words.windowsNotice),
        if (here.target == _Target.emulated)
          Note(
            onAppleSilicon ? words.emulationNotice : words.emulationNoticeOther(other: here.other, native: here.native),
          ),
        if (docker.isImageOurs) Note(words.rebuildAfter),
      ],
    );
  }
}
