import 'package:material_ui/material_ui.dart';

/// Text that may be of the daemon: a path, a command or an English reason. In a language that reads from right to left
/// it keeps its own direction. Otherwise the slash that `/usr/bin` starts with would stand after it, and the full stop
/// of an English sentence before it. It stays at the same side as the words around it.
class Words extends StatelessWidget {
  /// Creates the text.
  const Words(this.text, {super.key, this.style, this.textAlign});

  /// Arabic, Hebrew and the other letters that are written from right to left.
  static final _rightToLeft = RegExp('[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFC]');

  /// What keeps its own direction within a sentence of them: a path, a size or a time, and `warning+`. Otherwise "8 GB"
  /// would read "GB 8".
  static final _parts = RegExp(r'~?/[\w./@-]*\w|\d[\d.,]* ?(?:[KMG]B|ms|min|s)\b|\b[a-z]+\+');

  /// The text.
  final String text;

  /// Its style.
  final TextStyle? style;

  /// The side it is at, in the direction of the language; its start without one.
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    if (Directionality.of(context) == TextDirection.ltr) return Text(text, style: style, textAlign: textAlign);
    if (_rightToLeft.hasMatch(text)) {
      final isolated = text.replaceAllMapped(_parts, (part) => '\u2066${part[0]}\u2069');
      return Text(isolated, style: style, textAlign: textAlign);
    }
    return Text(
      text,
      style: style,
      textDirection: TextDirection.ltr,
      textAlign: textAlign == TextAlign.end ? TextAlign.left : TextAlign.right,
    );
  }
}
