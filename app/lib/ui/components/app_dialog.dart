import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../theme/colors.dart';
import '../theme/width_class.dart';
import 'basics.dart';
import 'default_button.dart';
import 'selectable.dart';

/// Asks before something that cannot be undone, or with another [kind] before something that takes long. True when the
/// user confirms; Escape and a click outside mean no.
Future<bool> confirmDanger(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  ButtonKind kind = ButtonKind.danger,
}) async {
  final answer = await showAppDialog<bool>(
    context,
    (context) => AppDialog(
      title: title,
      message: message,
      buttons: [
        AppButton(context.t.common.cancel, onPressed: () => Navigator.pop(context, false)),
        AppButton(confirm, kind: kind, onPressed: () => Navigator.pop(context, true)),
      ],
    ),
  );
  return answer ?? false;
}

/// Tells the user that something did not work, and why.
Future<void> showFailure(BuildContext context, {required String title, required String message}) => showAppDialog<void>(
  context,
  (context) => AppDialog(
    title: title,
    message: message,
    buttons: [AppButton(context.t.common.ok, kind: ButtonKind.primary, onPressed: () => Navigator.pop(context))],
  ),
);

/// Opens a small dialog over the page. [builder] returns an [AppDialog]. Escape and a click outside close it.
Future<T?> showAppDialog<T>(BuildContext context, WidgetBuilder builder) =>
    showDialog<T>(context: context, barrierColor: context.colors.scrim, builder: builder);

/// The frame of a dialog: a question or a message, with its buttons.
class AppDialog extends StatelessWidget {
  /// Creates the frame.
  const AppDialog({super.key, required this.title, this.message, this.children = const [], required this.buttons});

  /// The title.
  final String title;

  /// The text under the title.
  final String? message;

  /// Between the text and the buttons: a field, or a list of choices.
  final List<Widget> children;

  /// In reading order for a wide window: Cancel first. Return presses the default one ([DefaultButton]), which a button
  /// that removes something never is.
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final buttons = DefaultButton.among(this.buttons);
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
              if (message case final message?)
                Selectable(
                  child: Text(message, style: text.bodyMedium!.copyWith(color: context.colors.textMuted)),
                ),
              ...children,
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
