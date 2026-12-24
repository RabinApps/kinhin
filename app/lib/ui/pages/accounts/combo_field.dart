import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../components/fields.dart';
import '../../components/line_icon.dart';
import '../../theme/colors.dart';

/// A text field with suggestions: the user types a value, or picks one from the list. The list shows what contains the
/// typed text.
class ComboField extends StatefulWidget {
  /// Creates the field. A null [onChanged] disables it.
  const ComboField({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.listLabel,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.onCommit,
    this.hint,
  });

  /// The label over it.
  final String label;

  /// Its name for a screen reader.
  final String semanticLabel;

  /// What the button that opens the list does.
  final String listLabel;

  /// The text.
  final String value;

  /// The suggestions.
  final List<String> options;

  /// Called with each change.
  final ValueChanged<String>? onChanged;

  /// Called when the user picks a suggestion, presses Enter, or leaves the field.
  final VoidCallback onCommit;

  /// Shown while it is empty.
  final String? hint;

  @override
  State<ComboField> createState() => _ComboFieldState();
}

class _ComboFieldState extends State<ComboField> {
  final _menu = MenuController();

  /// Whether the user typed since the list last closed. Before that, it shows everything.
  bool _typed = false;

  List<String> get _matches {
    final text = widget.value.trim().toLowerCase();
    return [
      for (final option in widget.options)
        if (!_typed || option.toLowerCase().contains(text)) option,
    ];
  }

  void _type(String text) {
    setState(() => _typed = true);
    widget.onChanged!(text);
    if (widget.options.isNotEmpty) _menu.open();
  }

  void _commit() {
    _menu.close();
    widget.onCommit();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme.bodyMedium!;
    final enabled = widget.onChanged != null;
    final matches = _matches;
    return Labelled(
      label: widget.label,
      child: LayoutBuilder(
        builder: (context, constraints) => MenuAnchor(
          controller: _menu,
          onClose: () {
            if (mounted) setState(() => _typed = false);
          },
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(colors.surface),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            maximumSize: WidgetStatePropertyAll(Size(max(480, constraints.maxWidth), 320)),
          ),
          menuChildren: [
            for (final option in matches)
              // Part of the field: a click on it does not leave the field.
              TextFieldTapRegion(
                child: MenuItemButton(
                  requestFocusOnHover: false,
                  onPressed: () {
                    widget.onChanged!(option);
                    widget.onCommit();
                  },
                  style: MenuItemButton.styleFrom(
                    minimumSize: Size(constraints.maxWidth, 32),
                    textStyle: text,
                    foregroundColor: colors.text,
                  ),
                  child: Text(option),
                ),
              ),
          ],
          child: Stack(
            alignment: AlignmentDirectional.centerEnd,
            children: [
              Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (focused) {
                  if (!focused && enabled) _commit();
                },
                child: AppTextField(
                  label: '',
                  semanticLabel: widget.semanticLabel,
                  value: widget.value,
                  hint: widget.hint,
                  onChanged: enabled ? _type : null,
                  onSubmitted: (_) => _commit(),
                ),
              ),
              TextFieldTapRegion(
                child: Container(
                  margin: const EdgeInsetsDirectional.only(end: 2),
                  color: colors.surface,
                  child: IconButton(
                    tooltip: widget.listLabel,
                    onPressed: enabled && widget.options.isNotEmpty
                        ? () => _menu.isOpen ? _menu.close() : _menu.open()
                        : null,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 30, height: 28),
                    style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                    icon: const LineIconView(LineIcon.down),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
