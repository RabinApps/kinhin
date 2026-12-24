import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/base_images.dart';
import '../../../models/runtimes/container_pool_draft.dart';
import '../../../models/runtimes/runtime_settings.dart';
import '../../../state/config_controller.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../words/runtimes_text.dart';
import 'save_settings.dart';

/// Adds a named pool of Apple containers, or changes one.
class ContainerPoolSheet extends StatefulWidget {
  /// Creates the sheet in the section [container]; [original] is the pool to change.
  const ContainerPoolSheet(this.container, {super.key, this.original});

  /// The section when the sheet opened: its values stand in the blank fields.
  final ContainerSettings container;

  /// The pool to change; null to add one.
  final ContainerPool? original;

  @override
  State<ContainerPoolSheet> createState() => _ContainerPoolSheetState();
}

class _ContainerPoolSheetState extends State<ContainerPoolSheet> {
  late final ContainerPoolDraft _draft = switch (widget.original) {
    null => ContainerPoolDraft(),
    final original => ContainerPoolDraft.of(original),
  };
  bool _tried = false;

  Future<void> _save(PoolProblem? problem) async {
    setState(() => _tried = true);
    if (problem != null) return;
    final saved = await saveSettings(context, (now) {
      final container = now.container ?? widget.container;
      final name = widget.original?.name;
      final original = container.pools.where((pool) => pool.name == name).firstOrNull;
      return _draft.editsFor(container, original: original);
    });
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.runtimesPage.poolSheet;
    final container = widget.container;
    final problem = _draft.problemIn(container, original: widget.original);
    // An empty form is not wrong yet; a number that cannot be is.
    final shown = _tried || problem == PoolProblem.idleOverMax ? problem : null;
    final saving = context.select((ConfigController config) => config.pending != null);
    AppTextField field(
      String label,
      String value,
      ValueChanged<String> set, {
      String? hint,
      bool digits = false,
      bool mono = false,
      int lines = 1,
    }) => AppTextField(
      label: label,
      value: value,
      hint: hint,
      digitsOnly: digits,
      mono: mono,
      lines: lines,
      onChanged: (text) => setState(() => set(text)),
    );
    String inherits(Object value) => words.inherits(value: '$value');
    return AppSheet(
      title: widget.original == null ? words.addTitle : words.editTitle,
      maxWidth: 520,
      actions: [
        AppButton(t.common.cancel, onPressed: () => Navigator.pop(context)),
        AppButton(t.common.save, kind: ButtonKind.primary, onPressed: saving ? null : () => _save(problem)),
      ],
      children: [
        if (container.pools.isEmpty) Text(words.firstPool, style: Theme.of(context).textTheme.bodySmall),
        FieldGrid(
          children: [
            field(words.name, _draft.name, (text) => _draft.name = text, hint: words.nameHint),
            field(
              words.labels,
              _draft.labels,
              (text) => _draft.labels = text,
              hint: container.labels.isEmpty ? words.labelsHint : inherits(container.labels.join(', ')),
            ),
          ],
        ),
        FieldGrid(
          minWidth: 105,
          children: [
            field(
              words.cpus,
              _draft.cpus,
              (text) => _draft.cpus = text,
              digits: true,
              hint: inherits(container.shape.cpus),
            ),
            field(
              t.runtimesPage.capacity.memory,
              _draft.memory,
              (text) => _draft.memory = text,
              digits: true,
              hint: inherits(container.shape.memoryGb),
            ),
            field(words.most, _draft.max, (text) => _draft.max = text, digits: true, hint: words.noLimit),
            field(
              words.idleFloor,
              _draft.minIdle,
              (text) => _draft.minIdle = text,
              digits: true,
              hint: inherits(container.minIdle),
            ),
          ],
        ),
        Labelled(
          label: words.docker,
          child: AppSegments<bool?>(
            value: _draft.docker,
            options: {
              null: container.docker ? words.dockerDefaultOn : words.dockerDefaultOff,
              true: words.on,
              false: words.off,
            },
            onChanged: (docker) => setState(() => _draft.docker = docker),
          ),
        ),
        AppCheckbox(
          words.takesUnclaimed,
          detail: words.defaultHelp,
          value: _draft.isDefault,
          onChanged: (on) => setState(() => _draft.isDefault = on),
        ),
        field(words.image, _draft.image, (text) => _draft.image = text, hint: inherits(container.image)),
        field(
          words.baseImage,
          _draft.baseImage,
          (text) => _draft.baseImage = text,
          hint: inherits(container.baseImage ?? ImageCatalog.linuxContainer.usual),
        ),
        field(words.flags, _draft.flags, (text) => _draft.flags = text, mono: true, lines: 3),
        Text(words.help, style: Theme.of(context).textTheme.bodySmall),
        if (shown != null) Note(t.poolProblem(shown, _draft), color: context.colors.error),
      ],
    );
  }
}
