import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/base_images.dart';
import '../../../models/runtimes/capacity_draft.dart';
import '../../../models/runtimes/idle_floors.dart';
import '../../../schema/config_file.dart';
import '../../../state/capacity_controller.dart';
import '../../../state/job_places.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../components/terminal_command.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';
import 'base_image_field.dart';
import 'build_image_button.dart';
import 'capacity_card.dart';
import 'named_images.dart';
import 'runtime_card.dart';
import 'save_settings.dart';
import 'setting_box.dart';

/// That this daemon makes no image for Tart, and the command that lists those it can use.
class TartImagesByHand extends StatelessWidget {
  /// Creates the part.
  const TartImagesByHand({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t.runtimesPage.image;
    return TerminalCommand(tartList, why: t.noTartImages, name: t.base);
  }
}

/// The images of Tart and how many VMs wait on each.
class TartSettings extends StatelessWidget {
  /// Creates the settings.
  const TartSettings(this.view, {super.key});

  /// What there is to show.
  final RuntimesView view;

  /// The size and time of the first macOS image.
  static const _imageGb = 60;

  Future<bool> _saveBase(BuildContext context, String? reference) => saveSettings(
    context,
    (_) => [
      SetValues({'base_image': reference}),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage;
    final colors = context.colors;
    final RuntimesView(:settings, :enabled, :status) = view;
    final tool = status?.tools[RuntimeId.tart];
    final installed = tool?.installed ?? false;
    final built = tool?.status.builtImages?.contains(settings.image) ?? false;
    final macOsIssue = context.watch<CapacityController>().issueOf(const {IdleFloor.macOs});
    final linux = settings.tartRunsLinux;
    final canBuild = context.select((RuntimesController runtimes) => runtimes.canBuild);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingBox(
          title: words.image.base,
          badges: [
            if (tool != null)
              Text(
                !installed
                    ? words.image.needsTart
                    : built
                    ? words.image.ready
                    : words.image.notPrepared,
                style: Theme.of(context).textTheme.bodySmall!.copyWith(color: built ? colors.ok : colors.warn),
              ),
          ],
          buttons: [
            if (installed && canBuild)
              BuildImageButton(
                RuntimeId.tart,
                settings.image,
                label: built ? words.image.rebuild : words.image.prepare,
                built: built,
                title: words.rebuild.tartTitle,
                message: words.rebuild.tartMessage,
                confirm: words.rebuild.confirm,
              ),
          ],
          children: [
            if (linux)
              Text(words.tartLinux.chosenBelow, style: Theme.of(context).textTheme.bodySmall)
            else
              BaseImageField(
                catalog: ImageCatalog.tart,
                value: settings.baseImage,
                savedNote: words.image.saved,
                onChanged: enabled ? (reference) => _saveBase(context, reference) : null,
              ),
            if (installed && !canBuild)
              const TartImagesByHand()
            else if (installed && !built && !linux)
              Text(
                words.image.cost(gb: _imageGb, time: words.image.costTime),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        JobPanel(JobPlaces.image(RuntimeId.tart, settings.image)),
        RowBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FieldGrid(
                minWidth: 120,
                children: [
                  Tooltip(
                    message: words.idle.withoutRestart,
                    child: CapacityStepper(
                      CapacityField.imageMinIdle,
                      label: words.idle.keepIdle,
                      floors: const {IdleFloor.defaultImage},
                    ),
                  ),
                  CapacityStepper(CapacityField.warmPool, label: words.idle.warmVms, help: words.idle.warmHint),
                ],
              ),
              Note(words.idle.macOsLimit(n: macOsVmsPerMac), color: macOsIssue == null ? null : colors.error),
            ],
          ),
        ),
        if (installed)
          NamedImages(
            settings: settings,
            status: status,
            enabled: enabled,
            counts: (image) => [
              CapacityStepper(CapacityField.namedImageWarmPool, image: image.name, label: words.idle.vmsKeptReady),
              Tooltip(
                message: words.idle.withoutRestart,
                child: CapacityStepper(
                  CapacityField.namedImageMinIdle,
                  image: image.name,
                  label: words.idle.keepIdle,
                  floors: const {IdleFloor.namedImage},
                ),
              ),
            ],
          ),
        const SizedBox(height: 14),
        AppCheckbox(
          words.tartLinux.toggle,
          value: linux,
          onChanged: enabled && (installed || linux)
              ? (on) => _saveBase(context, on ? ImageCatalog.defaultTartLinux : null).ignore()
              : null,
        ),
        if (linux && settings.labels.any((label) => label.toLowerCase() == 'macos'))
          Note(words.tartLinux.labelWarning, color: colors.warn)
        else
          Note(words.tartLinux.hint),
        if (linux)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: BaseImageField(
              label: words.tartLinux.base,
              catalog: ImageCatalog.tartLinux,
              value: settings.baseImage,
              savedNote: words.image.saved,
              onChanged: enabled ? (reference) => _saveBase(context, reference) : null,
            ),
          ),
      ],
    );
  }
}
