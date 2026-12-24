import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/base_images.dart';
import '../../../models/runtimes/capacity_draft.dart';
import '../../../models/runtimes/idle_floors.dart';
import '../../../models/runtimes/runtime_edits.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/config_file.dart';
import '../../../state/capacity_controller.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../theme/colors.dart';
import 'base_image_field.dart';
import 'build_image_button.dart';
import 'capacity_card.dart';
import 'commit_field.dart';
import 'runtime_card.dart';
import 'save_settings.dart';
import 'setting_box.dart';

/// The images of Tart and how many VMs wait on each.
class TartSettings extends StatefulWidget {
  /// Creates the settings.
  const TartSettings(this.view, {super.key});

  /// What there is to show.
  final RuntimesView view;

  @override
  State<TartSettings> createState() => _TartSettingsState();
}

class _TartSettingsState extends State<TartSettings> {
  /// The size and time of the first macOS image.
  static const _imageGb = 60;

  String? _removed;

  Future<bool> _saveBase(String? reference) => saveSettings(
    context,
    (_) => [
      writeOrRemove(const ['base_image'], reference),
    ],
  );

  Future<void> _remove(String name) async {
    final removed = await saveSettings(
      context,
      (now) => [
        for (final (index, image) in now.images.indexed)
          if (image.name == name) RemoveValue(['images', index]),
      ],
    );
    if (removed && mounted) setState(() => _removed = name);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage;
    final colors = context.colors;
    final RuntimesView(:settings, :enabled, :status) = widget.view;
    final tool = status?.tools[RuntimeId.tart];
    final installed = tool?.installed ?? false;
    final built = tool?.builtImages?.contains(settings.image) ?? false;
    final macOsIssue = context.watch<CapacityController>().issueOf(const {IdleFloor.macOs});
    final linux = settings.tartRunsLinux;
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
            if (installed)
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
                onChanged: enabled ? _saveBase : null,
              ),
            if (installed && !built && !linux)
              Text(
                words.image.cost(gb: _imageGb, time: words.image.costTime),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        JobPanel(RuntimesController.imagePlace(RuntimeId.tart, settings.image)),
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
        if (installed) ...[
          _Heading(words.images.title),
          for (final image in settings.images)
            _ImageBox(image, widget.view, key: ValueKey(image.name), onRemove: () => _remove(image.name).ignore()),
          if (_removed case final name?) Note(words.images.removed(name: name)),
          _NewImage(widget.view),
        ],
        const SizedBox(height: 14),
        AppCheckbox(
          words.tartLinux.toggle,
          value: linux,
          onChanged: enabled && (installed || linux)
              ? (on) => _saveBase(on ? ImageCatalog.defaultTartLinux : null).ignore()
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
              onChanged: enabled ? _saveBase : null,
            ),
          ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Text(text, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: context.colors.textMuted)),
  );
}

/// A further image, for the jobs that ask for its labels.
class _ImageBox extends StatelessWidget {
  const _ImageBox(this.image, this.view, {super.key, required this.onRemove});

  final NamedImage image;
  final RuntimesView view;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage;
    final colors = context.colors;
    final built = view.status?.tools[RuntimeId.tart]?.builtImages?.contains(image.name) ?? false;
    Future<bool> save(String key, Object? value) => saveSettings(
      context,
      (now) => [
        for (final (index, other) in now.images.indexed)
          if (other.name == image.name) writeOrRemove(['images', index, key], value),
      ],
    );
    return SettingBox(
      title: image.name,
      badges: [
        Text(
          built ? words.image.ready : words.image.notPrepared,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(color: built ? colors.ok : colors.warn),
        ),
      ],
      buttons: [
        BuildImageButton(
          RuntimeId.tart,
          image.name,
          label: built ? words.images.rebuild : words.images.prepare,
          built: built,
          title: words.rebuild.namedTitle(name: image.name),
          message: words.rebuild.namedMessage,
          confirm: words.rebuild.confirm,
        ),
        AppButton(t.common.remove, small: true, onPressed: view.enabled ? onRemove : null),
      ],
      children: [
        FieldGrid(
          children: [
            CommitField(
              label: words.images.labels,
              hint: words.images.labelsHint,
              value: image.labels.join(', '),
              onCommit: view.enabled ? (text) => save('labels', parseLabels(text)) : null,
            ),
            BaseImageField(
              label: words.image.base,
              catalog: ImageCatalog.tart,
              value: image.baseImage,
              savedNote: words.image.savedNamed(name: image.name),
              onChanged: view.enabled ? (reference) => save('base_image', reference) : null,
            ),
          ],
        ),
        FieldGrid(
          minWidth: 120,
          children: [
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
        JobPanel(RuntimesController.imagePlace(RuntimeId.tart, image.name)),
      ],
    );
  }
}

/// The form that adds an image.
class _NewImage extends StatefulWidget {
  const _NewImage(this.view);

  final RuntimesView view;

  @override
  State<_NewImage> createState() => _NewImageState();
}

class _NewImageState extends State<_NewImage> {
  /// Most people who want a second image want Xcode in it.
  static const _suggested = 'ghcr.io/cirruslabs/macos-tahoe-xcode:latest';

  String _name = '';
  String? _baseImage = _suggested;

  Future<void> _add() async {
    final added = await saveSettings(context, (now) => [addImageEdit(_name, _baseImage, existing: now.images)]);
    if (added && mounted) setState(() => _name = '');
  }

  @override
  Widget build(BuildContext context) {
    final words = context.t.runtimesPage.images;
    final name = _name.trim();
    final exists = widget.view.settings.images.any((image) => image.name == name);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          FieldGrid(
            children: [
              AppTextField(
                label: '',
                semanticLabel: words.newName,
                hint: words.newName,
                value: _name,
                error: exists ? words.exists(name: name) : null,
                onChanged: (text) => setState(() => _name = text),
              ),
              BaseImageField(
                catalog: ImageCatalog.tart,
                value: _baseImage,
                onChanged: (reference) async {
                  setState(() => _baseImage = reference);
                  return true;
                },
              ),
            ],
          ),
          AppButton(words.add, small: true, onPressed: widget.view.enabled && name.isNotEmpty && !exists ? _add : null),
        ],
      ),
    );
  }
}
