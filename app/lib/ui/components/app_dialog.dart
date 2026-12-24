import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../theme/colors.dart';
import '../theme/width_class.dart';
import 'basics.dart';

/// Asks before something that cannot be undone. True when the user confirms; Escape and a click outside mean no. With
/// another [kind] of button it asks before something that only takes long or gets in the way.
Future<bool> confirmDanger(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  ButtonKind kind = ButtonKind.danger,
}) async {
  final answer = await _show<bool>(
    context,
    title: title,
    message: message,
    buttons: (context) => [
      AppButton(context.t.common.cancel, onPressed: () => Navigator.pop(context, false)),
      AppButton(confirm, kind: kind, onPressed: () => Navigator.pop(context, true)),
    ],
  );
  return answer ?? false;
}

/// Tells the user that something did not work, and why.
Future<void> showFailure(BuildContext context, {required String title, required String message}) => _show<void>(
  context,
  title: title,
  message: message,
  buttons: (context) => [
    AppButton(context.t.common.ok, kind: ButtonKind.primary, onPressed: () => Navigator.pop(context)),
  ],
);

Future<T?> _show<T>(
  BuildContext context, {
  required String title,
  required String message,
  required List<Widget> Function(BuildContext) buttons,
}) => showDialog<T>(
  context: context,
  barrierColor: context.colors.scrim,
  builder: (context) => _AppDialog(title: title, message: message, buttons: buttons(context)),
);

class _AppDialog extends StatelessWidget {
  const _AppDialog({required this.title, required this.message, required this.buttons});

  final String title;
  final String message;

  /// In reading order for a wide window: Cancel first.
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final narrow = WidthClass.of(MediaQuery.sizeOf(context).width).isNarrow;
    return Dialog(
      backgroundColor: context.colors.surface,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: context.colors.line),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: narrow ? double.infinity : 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Semantics(namesRoute: true, child: Text(title, style: text.titleLarge)),
              Text(message, style: text.bodyMedium!.copyWith(color: context.colors.textMuted)),
              const SizedBox(height: 4),
              if (narrow)
                ...buttons.reversed
              else
                Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: buttons),
            ],
          ),
        ),
      ),
    );
  }
}
