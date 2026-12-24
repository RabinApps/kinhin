import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'basics.dart';

/// The button that Return presses in its sheet, dialog or page, wherever the focus is.
///
/// Three things come first: a focused control that Return activates, a field that does something with Return itself, and
/// a field of several lines, where it starts a new one. A button behind an open sheet or drawer does not hear it.
class DefaultButton extends StatefulWidget {
  /// Makes [button] the default one. While it is disabled, Return does nothing.
  const DefaultButton(this.button, {super.key});

  /// The button.
  final AppButton button;

  /// The [buttons] of a sheet or dialog, the first [AppButton.isDefault] one of them as its default.
  static List<Widget> among(List<Widget> buttons) {
    final chosen = buttons.whereType<AppButton>().where((button) => button.isDefault).firstOrNull;
    return [for (final button in buttons) button == chosen ? DefaultButton(chosen!) : button];
  }

  @override
  State<DefaultButton> createState() => _DefaultButtonState();
}

class _DefaultButtonState extends State<DefaultButton> {
  /// The key press that a default button used. It may have closed a sheet, and must not press the button behind it too.
  static KeyEvent? _used;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addLateKeyEventHandler(_onKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeLateKeyEventHandler(_onKey);
    super.dispose();
  }

  KeyEventResult _onKey(KeyEvent event) {
    final press = widget.button.onPressed;
    if (press == null || identical(event, _used) || !_isReturn(event) || !_isInFront || _fieldWantsReturn) {
      return KeyEventResult.ignored;
    }
    _used = event;
    press();
    return KeyEventResult.handled;
  }

  static bool _isReturn(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    return event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        !(keyboard.isShiftPressed || keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isMetaPressed);
  }

  bool get _isInFront =>
      mounted && (ModalRoute.of(context)?.isCurrent ?? true) && !(Scaffold.maybeOf(context)?.isDrawerOpen ?? false);

  static bool get _fieldWantsReturn {
    final field = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
    if (field == null || field.widget.readOnly) return false;
    return field.widget.maxLines != 1 ||
        field.widget.onSubmitted != null ||
        // Return ends the word that an input method is putting together.
        field.textEditingValue.composing.isValid;
  }

  @override
  Widget build(BuildContext context) => widget.button;
}
