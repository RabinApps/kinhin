import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/capacity_draft.dart';
import '../../../models/runtimes/idle_floors.dart';
import '../../../schema/config_file.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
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
              AppSelect<bool>(
                label: words.docker.architecture,
                value: docker.emulated,
                options: {false: words.docker.native, true: words.docker.emulated},
                onChanged: view.enabled
                    ? (emulated) => saveSettings(
                        context,
                        (_) => [
                          emulated
                              ? const SetValue(['docker', 'platform'], 'linux/amd64')
                              : const RemoveValue(['docker', 'platform']),
                        ],
                      )
                    : null,
              ),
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
              if (docker.emulated) Note(words.docker.emulationNotice),
              Note(words.docker.rebuildAfter),
            ],
          ),
        ),
      ],
    );
  }
}
