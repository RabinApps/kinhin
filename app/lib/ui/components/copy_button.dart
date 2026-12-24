import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import 'basics.dart';

/// Puts [text] on the clipboard, and says so for a moment.
class CopyButton extends StatefulWidget {
  /// Creates the button. [name] says to a screen reader what it copies.
  const CopyButton(this.text, {super.key, this.label, this.name});

  /// What it copies.
  final String text;

  /// What it says; "Copy" without one.
  final String? label;

  /// What the text is, where several of these buttons are close together.
  final String? name;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  Timer? _copied;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    _copied?.cancel();
    setState(() => _copied = Timer(const Duration(seconds: 2), () => setState(() => _copied = null)));
  }

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.common;
    final label = _copied == null ? widget.label ?? t.copy : t.copied;
    final button = AppButton(label, small: true, onPressed: _copy);
    return switch (widget.name) {
      final name? when _copied == null => Semantics(
        label: t.copyNamed(name: name),
        button: true,
        onTap: _copy,
        excludeSemantics: true,
        child: button,
      ),
      _ => button,
    };
  }
}
