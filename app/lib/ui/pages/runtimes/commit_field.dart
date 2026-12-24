import 'package:material_ui/material_ui.dart';

import '../../components/fields.dart';

/// A text field whose text counts when the user is done with it: with Enter, or on leaving the field. Until then, and
/// while the change is being written, it keeps what was typed.
class CommitField extends StatefulWidget {
  /// Creates the field.
  const CommitField({
    super.key,
    this.label = '',
    this.semanticLabel,
    required this.value,
    required this.onCommit,
    this.hint,
    this.error,
    this.mono = false,
  });

  /// The label over it; empty for none, and then [semanticLabel] names it.
  final String label;

  /// Its name for a screen reader when it has no [label].
  final String? semanticLabel;

  /// The text that counts now.
  final String value;

  /// Takes the new text. When it is done, the field shows [value] again. Null disables the field.
  final Future<void> Function(String text)? onCommit;

  /// Shown while it is empty.
  final String? hint;

  /// What is wrong with the text.
  final String? error;

  /// Whether it holds a command, a path or code.
  final bool mono;

  @override
  State<CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends State<CommitField> {
  String? _typed;
  bool _committing = false;

  Future<void> _commit() async {
    final typed = _typed;
    if (typed == null || _committing) return;
    _committing = true;
    if (typed != widget.value) await widget.onCommit?.call(typed);
    _committing = false;
    if (mounted && _typed == typed) setState(() => _typed = null);
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) => focused ? null : _commit().ignore(),
    child: AppTextField(
      label: widget.label,
      semanticLabel: widget.semanticLabel,
      value: _typed ?? widget.value,
      onChanged: widget.onCommit == null ? null : (text) => setState(() => _typed = text),
      onSubmitted: (_) => _commit().ignore(),
      hint: widget.hint,
      error: widget.error,
      mono: widget.mono,
    ),
  );
}
