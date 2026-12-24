import 'package:material_ui/material_ui.dart';

/// Lets the user select and copy the text of [child] with the pointer. The words stay plain text to a screen reader, the
/// Tab key passes them by, and buttons among them work; [NotSelectable] keeps their labels out of the selection.
///
/// Not for a row that opens something: there a click belongs to the row.
class Selectable extends StatefulWidget {
  /// Creates the area.
  const Selectable({super.key, required this.child});

  /// The text, and what is among it.
  final Widget child;

  @override
  State<Selectable> createState() => _SelectableState();
}

class _SelectableState extends State<Selectable> {
  final _focus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectionArea(focusNode: _focus, child: widget.child);
}

/// Keeps [child] out of the [Selectable] around it.
class NotSelectable extends StatelessWidget {
  /// Creates the exception.
  const NotSelectable({super.key, required this.child});

  /// A button or a badge.
  final Widget child;

  @override
  Widget build(BuildContext context) => SelectionContainer.disabled(child: child);
}
