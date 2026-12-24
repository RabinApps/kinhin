import 'package:flutter/services.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/log_buffer.dart';
import '../../../schema/host_info.dart';
import '../../../state/host_controller.dart';
import '../../components/fields.dart';
import '../../components/line_icon.dart';
import '../../theme/colors.dart';

/// What the user looks for in the log, and which place they are at. Not the filter: every line stays in view.
class LogFind extends ChangeNotifier {
  bool _isOpen = false;
  int _openings = 0;
  String _text = '';
  LogMatch? _current;
  List<LogMatch> _matches = const [];

  /// Whether the bar is there.
  bool get isOpen => _isOpen;

  /// What is looked for.
  String get text => _text;
  set text(String text) {
    _text = text;
    // The newest place of the new text.
    _current = null;
    notifyListeners();
  }

  /// The place that the user is at; null when there is none.
  LogMatch? get current => _current;

  /// Where the text is, after the last [lookAt].
  List<LogMatch> get matches => _matches;

  /// The number of [current] among the [matches], from 1.
  int get position => _current == null ? 0 : _matches.indexOf(_current!) + 1;

  /// Finds the text in the lines on screen. The place stays the same as long as its line is there.
  void lookAt(List<LogEntry> entries) {
    _matches = _isOpen ? findInLog(entries, _text) : const [];
    if (!_matches.contains(_current)) _current = _matches.lastOrNull;
  }

  /// How often the user asked for the bar.
  int get openings => _openings;

  /// Shows the bar.
  void open() {
    _openings++;
    _isOpen = true;
    notifyListeners();
  }

  /// Takes the bar away. The text is there again when it comes back.
  void close() {
    _isOpen = false;
    notifyListeners();
  }

  /// Goes [step] places on, from the last to the first and back.
  void move(int step) {
    if (_matches.isEmpty) return;
    _current = _matches[(position - 1 + step) % _matches.length];
    notifyListeners();
  }
}

/// Opens [find] with Cmd+F, or Ctrl+F where that is the usual key, wherever the focus is; G with the same key goes to the
/// next place, and with Shift to the previous one.
class LogFindKeys extends StatefulWidget {
  /// Creates the watcher around [child].
  const LogFindKeys(this.find, {super.key, required this.child});

  /// What the keys act on.
  final LogFind find;

  /// The log.
  final Widget child;

  @override
  State<LogFindKeys> createState() => _LogFindKeysState();
}

class _LogFindKeysState extends State<LogFindKeys> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    // A sheet or dialog over the page has the keys.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final onMac = context.read<HostController>().value?.system == HostSystem.macos;
    bool pressed(LogicalKeyboardKey key, {bool shift = false}) =>
        SingleActivator(key, meta: onMac, control: !onMac, shift: shift).accepts(event, HardwareKeyboard.instance);
    final find = widget.find;
    if (pressed(LogicalKeyboardKey.keyF)) {
      find.open();
    } else if (find.isOpen && pressed(LogicalKeyboardKey.keyG)) {
      find.move(1);
    } else if (find.isOpen && pressed(LogicalKeyboardKey.keyG, shift: true)) {
      find.move(-1);
    } else {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The field for the text, the number of the place, and the buttons. Enter goes on, Shift+Enter back, Escape closes.
class LogFindBar extends StatefulWidget {
  /// Creates the bar.
  const LogFindBar(this.find, {super.key, required this.oneLine});

  /// What it shows and changes.
  final LogFind find;

  /// Whether the field and the buttons are on one line.
  final bool oneLine;

  @override
  State<LogFindBar> createState() => _LogFindBarState();
}

class _LogFindBarState extends State<LogFindBar> {
  late final _text = TextEditingController(text: widget.find.text);
  final _focus = FocusNode();
  late int _openings = widget.find.openings;

  @override
  void initState() {
    super.initState();
    _focusField();
  }

  @override
  void didUpdateWidget(LogFindBar old) {
    super.didUpdateWidget(old);
    if (_openings == widget.find.openings) return;
    _openings = widget.find.openings;
    _focusField();
  }

  /// Asking for the bar once more starts a new text.
  void _focusField() {
    _focus.requestFocus();
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.logs.find;
    final find = widget.find;
    final any = find.matches.isNotEmpty;
    final style = Theme.of(context).textTheme.bodyMedium!;
    final field = Semantics(
      label: t.field,
      child: TextField(
        controller: _text,
        focusNode: _focus,
        autocorrect: false,
        enableSuggestions: false,
        onChanged: (text) => find.text = text,
        decoration: fieldDecoration(context, hint: t.field, style: style),
        style: style,
      ),
    );
    final count = Semantics(
      liveRegion: true,
      child: Text(
        find.text.isEmpty ? '' : (any ? t.count(n: find.position, total: find.matches.length) : t.none),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
    Widget button(LineIcon icon, String tooltip, VoidCallback? onPressed) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      icon: LineIconView(icon, color: onPressed == null ? context.colors.textMuted : null),
    );
    final buttons = [
      button(LineIcon.up, t.previous, any ? () => find.move(-1) : null),
      button(LineIcon.down, t.next, any ? () => find.move(1) : null),
      button(LineIcon.close, t.close, find.close),
    ];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): () => find.move(1),
        const SingleActivator(LogicalKeyboardKey.numpadEnter): () => find.move(1),
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): () => find.move(-1),
        const SingleActivator(LogicalKeyboardKey.escape): find.close,
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: context.colors.surfaceMuted, borderRadius: BorderRadius.circular(8)),
        child: widget.oneLine
            ? Row(
                spacing: 6,
                children: [
                  Expanded(child: field),
                  const SizedBox(width: 6),
                  count,
                  ...buttons,
                ],
              )
            : Column(
                children: [
                  field,
                  Row(
                    children: [
                      const SizedBox(width: 8),
                      Expanded(child: count),
                      ...buttons,
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
