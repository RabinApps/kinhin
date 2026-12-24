import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../theme/colors.dart';
import '../theme/width_class.dart';
import 'default_button.dart';
import 'line_icon.dart';
import 'selectable.dart';

/// Opens a sheet over the page: a form, or a closer look at one thing. [builder] returns an [AppSheet]. Escape and its
/// buttons close it; a click beside it does not, so nothing typed is lost by accident.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showDialog<T>(context: context, barrierDismissible: false, barrierColor: context.colors.scrim, builder: builder);

/// The frame of a sheet. In Narrow it fills the window; otherwise it is a box in the middle. Its actions stay in view
/// while [children] scroll. A resize changes its shape and keeps what was typed.
class AppSheet extends StatelessWidget {
  /// Creates the frame.
  const AppSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.maxWidth = 600,
    this.actions = const [],
    required this.children,
  });

  /// The title.
  final String title;

  /// A line under the title.
  final String? subtitle;

  /// The widest it gets outside Narrow.
  final double maxWidth;

  /// The buttons at the bottom, in reading order: Cancel first. Return presses the default one ([DefaultButton]).
  final List<Widget> actions;

  /// The body, from top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    final window = MediaQuery.sizeOf(context);
    final narrow = WidthClass.of(window.width).isNarrow;
    void close() => Navigator.maybePop(context).ignore();
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
      child: FocusScope(
        autofocus: true,
        child: Center(
          child: ConstrainedBox(
            constraints: narrow
                ? BoxConstraints.tight(window)
                : BoxConstraints(maxWidth: maxWidth, maxHeight: window.height - 48),
            child: Material(
              color: colors.surface,
              clipBehavior: Clip.antiAlias,
              shape: narrow
                  ? const RoundedRectangleBorder()
                  : RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: colors.line),
                    ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    constraints: BoxConstraints(minHeight: narrow ? 48 : 0),
                    padding: narrow
                        ? const EdgeInsetsDirectional.only(start: 4, end: 12)
                        : const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    decoration: narrow
                        ? BoxDecoration(
                            color: colors.surfaceMuted,
                            border: Border(bottom: BorderSide(color: colors.line)),
                          )
                        : null,
                    child: Row(
                      spacing: 6,
                      children: [
                        if (narrow)
                          IconButton(
                            onPressed: close,
                            tooltip: context.t.common.back,
                            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                            style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            icon: LineIconView(LineIcon.back, color: colors.text),
                          ),
                        Expanded(
                          child: Semantics(
                            namesRoute: true,
                            header: true,
                            child: Selectable(child: Text(title, style: text.titleLarge)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    // The same scroll view in every shape, so its fields survive a resize.
                    key: const ValueKey('body'),
                    fit: narrow ? FlexFit.tight : FlexFit.loose,
                    child: SingleChildScrollView(
                      primary: false,
                      padding: narrow ? const EdgeInsets.all(12) : const EdgeInsets.fromLTRB(20, 6, 20, 16),
                      child: _FirstField(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            if (subtitle case final subtitle?)
                              Selectable(
                                child: Text(subtitle, style: text.bodyMedium!.copyWith(color: colors.textMuted)),
                              ),
                            ...children,
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (actions.isNotEmpty)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 20, vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: colors.line)),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: DefaultButton.among(actions),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gives the keyboard to the first text field of [child] when the sheet opens, so that the user can type at once.
class _FirstField extends StatefulWidget {
  const _FirstField({required this.child});

  final Widget child;

  @override
  State<_FirstField> createState() => _FirstFieldState();
}

class _FirstFieldState extends State<_FirstField> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nodeIn(context)?.requestFocus();
    });
  }

  /// The node of the first field with one line in [element]. In an editor the keyboard would be a trap: Tab writes.
  static FocusNode? _nodeIn(BuildContext element) {
    FocusNode? found;
    element.visitChildElements((child) {
      found ??= switch (child.widget) {
        EditableText(:final focusNode, readOnly: false, maxLines: 1) => focusNode,
        _ => _nodeIn(child),
      };
    });
    return found;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
