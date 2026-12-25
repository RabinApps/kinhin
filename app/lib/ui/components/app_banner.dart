import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import '../theme/width_class.dart';
import 'line_icon.dart';
import 'selectable.dart';
import 'words.dart';

/// A message across the page. The text is never shortened, and can be selected.
class AppBanner extends StatelessWidget {
  /// Creates a banner in [color], with an optional [action] button.
  const AppBanner(this.message, {super.key, required this.widthClass, required this.color, this.action});

  /// The message.
  final String message;

  /// The window's class: in Narrow the button goes under the text.
  final WidthClass widthClass;

  /// The warning or the error colour, or the accent for something good to know.
  final Color color;

  /// What the user can do about it.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final words = Selectable(child: Words(message, style: Theme.of(context).textTheme.bodyMedium));
    // Beside large text there is no room for buttons.
    final isStacked = widthClass.isNarrow || MediaQuery.textScalerOf(context).scale(13) > 17;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          spacing: 10,
          crossAxisAlignment: isStacked ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            LineIconView(color == context.colors.accentText ? LineIcon.info : LineIcon.alert, color: color),
            Expanded(
              child: isStacked
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [words, ?action])
                  : words,
            ),
            if (!isStacked) ?action,
          ],
        ),
      ),
    );
  }
}
