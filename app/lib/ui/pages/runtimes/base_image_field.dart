import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/base_images.dart';
import '../../../rpc/rpc_failure.dart';
import '../../../state/runtimes_controller.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';
import '../../words/runtimes_text.dart';
import 'commit_field.dart';

/// Chooses a base image: one of a catalog, or any other by its reference. An image for Tart can be pinned to the exact
/// version that its registry serves.
class BaseImageField extends StatefulWidget {
  /// Creates the field.
  const BaseImageField({
    super.key,
    this.label = '',
    required this.catalog,
    required this.value,
    required this.onChanged,
    this.savedNote,
  });

  /// The label over it; without one it is called "Base image" to a screen reader.
  final String label;

  /// The images to offer.
  final ImageCatalog catalog;

  /// The image in the file; null for the usual one.
  final String? value;

  /// Takes the choice, and says whether it was saved. Null disables the field.
  final Future<bool> Function(String? reference)? onChanged;

  /// What to say once a choice was saved.
  final String? savedNote;

  @override
  State<BaseImageField> createState() => _BaseImageFieldState();
}

class _BaseImageFieldState extends State<BaseImageField> {
  /// The option that opens the text field. No reference is empty.
  static const _other = '';

  bool _typing = false;
  bool _resolving = false;
  String? _problem;
  String? _note;

  String get _reference => widget.value ?? widget.catalog.usual;

  Future<void> _choose(String reference) async {
    setState(() {
      _problem = _note = null;
      _typing = reference == _other;
    });
    if (!_typing) await _save(widget.catalog.stored(reference), widget.savedNote);
  }

  Future<void> _type(String text) async {
    final reference = text.trim();
    final problem = widget.catalog.problemWith(reference);
    setState(() => _problem = problem == null ? null : context.t.baseImageProblem(problem));
    if (problem == null) await _save(widget.catalog.stored(reference), widget.savedNote);
  }

  Future<void> _save(String? reference, String? note) async {
    if (reference == widget.value) return;
    final saved = await widget.onChanged?.call(reference) ?? false;
    if (saved && mounted) setState(() => _note = note);
  }

  Future<void> _pin() async {
    final t = context.t;
    setState(() {
      _problem = _note = null;
      _resolving = true;
    });
    try {
      final pinned = await context.read<RuntimesController>().pinImage(_reference);
      await _save(pinned.reference, pinned.message);
    } on RpcFailure catch (failure) {
      _problem = t.failureReason(failure);
    }
    if (mounted) setState(() => _resolving = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.runtimesPage.image;
    final catalog = widget.catalog;
    final enabled = widget.onChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSelect<String>(
          label: widget.label,
          semanticLabel: t.base,
          value: _typing ? _other : _reference,
          options: {
            for (final MapEntry(key: reference, value: title) in catalog.entries.entries)
              reference: catalog.omitsUsual && reference == catalog.usual ? t.usual(title: title) : title,
            _other: t.other,
          },
          onChanged: enabled ? _choose : null,
        ),
        if (_typing)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                CommitField(
                  semanticLabel: t.custom,
                  hint: t.customHint,
                  mono: true,
                  value: catalog.entries.containsKey(_reference) ? '' : _reference,
                  onCommit: enabled ? _type : null,
                ),
                if (catalog != ImageCatalog.linuxContainer)
                  Tooltip(
                    message: t.pinHelp,
                    child: AppButton(
                      _resolving ? t.resolving : t.pin,
                      small: true,
                      onPressed: enabled && !_resolving && !catalog.entries.containsKey(_reference) ? _pin : null,
                    ),
                  ),
              ],
            ),
          ),
        if (_problem case final problem?) Note(problem, color: context.colors.error),
        if (_note case final note?) Note(note, color: context.colors.ok),
      ],
    );
  }
}
