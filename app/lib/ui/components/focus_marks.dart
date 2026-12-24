import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Marks the control that the keyboard is on only while the user works with the keyboard. After a click the mark would
/// stay on some other control and look like a choice.
class FocusMarks extends StatefulWidget {
  /// Watches the pointer and the keyboard of [child].
  const FocusMarks({super.key, required this.child});

  /// The app.
  final Widget child;

  @override
  State<FocusMarks> createState() => _FocusMarksState();
}

class _FocusMarksState extends State<FocusMarks> {
  static final _keys = {
    LogicalKeyboardKey.tab,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _use(FocusHighlightStrategy.automatic);
    super.dispose();
  }

  void _use(FocusHighlightStrategy strategy) => FocusManager.instance.highlightStrategy = strategy;

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent && _keys.contains(event.logicalKey)) _use(FocusHighlightStrategy.alwaysTraditional);
    return false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _use(FocusHighlightStrategy.alwaysTouch),
    child: widget.child,
  );
}
