import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';

/// Code, a command or output, in lines that are never broken: a long one scrolls sideways inside the box. The text can
/// be selected.
class CodeBox extends StatelessWidget {
  /// Creates the box. Above [maxHeight] it scrolls, and shows the end first when [followEnd] is set.
  const CodeBox(this.text, {super.key, this.maxHeight = 240, this.followEnd = false});

  /// The text.
  final String text;

  /// The highest it gets.
  final double maxHeight;

  /// Whether the newest line is the last one and the one to see.
  final bool followEnd;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 8),
    constraints: BoxConstraints(maxHeight: maxHeight),
    decoration: BoxDecoration(
      color: context.colors.surfaceMuted,
      border: Border.all(color: context.colors.line),
      borderRadius: BorderRadius.circular(8),
    ),
    child: SingleChildScrollView(
      primary: false,
      reverse: followEnd,
      padding: const EdgeInsets.symmetric(vertical: 8),
      // Code reads from left to right in every language, and scrolls that way.
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(
          primary: false,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: SelectableText(text, style: monoStyle(context).copyWith(color: context.colors.textMuted)),
        ),
      ),
    ),
  );
}
