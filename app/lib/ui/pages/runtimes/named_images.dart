import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/base_images.dart';
import '../../../models/runtimes/runtime_edits.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../schema/config_file.dart';
import '../../../schema/runtimes_status.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../theme/colors.dart';
import 'base_image_field.dart';
import 'build_image_button.dart';
import 'commit_field.dart';
import 'save_settings.dart';
import 'setting_box.dart';

/// "More images": the further images of Tart, and the form that adds one. The Runtimes page and the setup have it.
class NamedImages extends StatefulWidget {
  /// Creates the part.
  const NamedImages({
    super.key,
    required this.settings,
    required this.status,
    required this.enabled,
    required this.counts,
    this.hint,
  });

  /// The settings in the file.
  final RuntimeSettings settings;

  /// The tools, which say what is built; null until they were looked at.
  final RuntimesStatus? status;

  /// Whether the settings can be changed now.
  final bool enabled;

  /// How many VMs wait on an image: the page stages these numbers, the setup saves them at once.
  final List<Widget> Function(NamedImage image) counts;

  /// What further images are for.
  final String? hint;

  @override
  State<NamedImages> createState() => _NamedImagesState();
}

class _NamedImagesState extends State<NamedImages> {
  String? _removed;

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
    final words = context.t.runtimesPage.images;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(words.title),
        if (widget.hint case final hint?) Note(hint),
        for (final image in widget.settings.images)
          _ImageBox(
            image,
            key: ValueKey(image.name),
            status: widget.status,
            enabled: widget.enabled,
            counts: widget.counts(image),
            onRemove: () => _remove(image.name).ignore(),
          ),
        if (_removed case final name?) Note(words.removed(name: name)),
        _NewImage(settings: widget.settings, enabled: widget.enabled),
      ],
    );
  }
}

/// Writes one value of the image [name], wherever the list has it by then.
Future<bool> _saveImage(BuildContext context, String name, String key, Object? value) => saveSettings(
  context,
  (now) => [
    for (final (index, image) in now.images.indexed)
      if (image.name == name) writeOrRemove(['images', index, key], value),
  ],
);

/// "VMs kept ready" of an image, saved with every click. While one number is being written only the last of the next
/// ones waits.
class SavedWarmPool extends StatefulWidget {
  /// Creates the stepper for [image].
  const SavedWarmPool(this.image, {super.key, required this.enabled});

  /// The most VMs that wait on a further image.
  static const most = 8;

  /// Which image.
  final NamedImage image;

  /// Whether the user can change it.
  final bool enabled;

  @override
  State<SavedWarmPool> createState() => _SavedWarmPoolState();
}

class _SavedWarmPoolState extends State<SavedWarmPool> {
  int? _wanted;
  bool _saving = false;

  Future<void> _save(int count) async {
    setState(() => _wanted = count);
    if (_saving) return;
    _saving = true;
    int? written;
    while (mounted && _wanted != written) {
      written = _wanted;
      if (!await _saveImage(context, widget.image.name, 'warm_pool', written)) break;
    }
    _saving = false;
    // Refused or done: the number in the file.
    if (mounted) setState(() => _wanted = null);
  }

  @override
  Widget build(BuildContext context) => AppStepper(
    label: context.t.runtimesPage.idle.vmsKeptReady,
    value: _wanted ?? widget.image.warmPool,
    max: SavedWarmPool.most,
    onChanged: widget.enabled || _saving ? _save : null,
  );
}

/// The name of a part of the card.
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
  const _ImageBox(
    this.image, {
    super.key,
    required this.status,
    required this.enabled,
    required this.counts,
    required this.onRemove,
  });

  final NamedImage image;
  final RuntimesStatus? status;
  final bool enabled;
  final List<Widget> counts;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage;
    final colors = context.colors;
    final built = status?.tools[RuntimeId.tart]?.builtImages?.contains(image.name) ?? false;
    Future<bool> save(String key, Object? value) => _saveImage(context, image.name, key, value);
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
        AppButton(
          t.common.remove,
          semanticLabel: t.common.about(action: t.common.remove, name: image.name),
          small: true,
          onPressed: enabled ? onRemove : null,
        ),
      ],
      children: [
        FieldGrid(
          children: [
            CommitField(
              label: words.images.labels,
              hint: words.images.labelsHint,
              value: image.labels.join(', '),
              onCommit: enabled ? (text) => save('labels', parseLabels(text)) : null,
            ),
            BaseImageField(
              label: words.image.base,
              catalog: ImageCatalog.tart,
              value: image.baseImage,
              savedNote: words.image.savedNamed(name: image.name),
              onChanged: enabled ? (reference) => save('base_image', reference) : null,
            ),
          ],
        ),
        FieldGrid(minWidth: 120, children: counts),
        JobPanel(RuntimesController.imagePlace(RuntimeId.tart, image.name)),
      ],
    );
  }
}

/// The form that adds an image.
class _NewImage extends StatefulWidget {
  const _NewImage({required this.settings, required this.enabled});

  final RuntimeSettings settings;
  final bool enabled;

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
    final exists = widget.settings.images.any((image) => image.name == name);
    final canAdd = widget.enabled && name.isNotEmpty && !exists;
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
                // Return belongs to this field, not to the page's default button, which would drop the name.
                onSubmitted: (_) => canAdd ? _add() : null,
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
          AppButton(words.add, small: true, onPressed: canAdd ? _add : null),
        ],
      ),
    );
  }
}
