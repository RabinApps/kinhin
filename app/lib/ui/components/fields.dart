import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'line_icon.dart';
import 'selectable.dart';

/// The label over a control, with the help or the error under it.
class Labelled extends StatelessWidget {
  /// Creates the frame of [child].
  const Labelled({super.key, required this.label, required this.child, this.help, this.error});

  /// The label. An empty one takes no room; then [child] must name itself to a screen reader.
  final String label;

  /// The control.
  final Widget child;

  /// A line under it.
  final String? help;

  /// What is wrong with the value; it takes the place of [help].
  final String? error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        if (label.isNotEmpty)
          ExcludeSemantics(
            child: Text(label, style: text.labelMedium!.copyWith(color: context.colors.textMuted)),
          ),
        child,
        if (error case final error?)
          Semantics(
            liveRegion: true,
            child: Selectable(
              child: Text(error, style: text.bodySmall!.copyWith(color: context.colors.error)),
            ),
          )
        else if (help case final help?)
          Text(help, style: text.bodySmall),
      ],
    );
  }
}

/// How high a control of one line is at the normal text size.
const _height = 36.0;

/// The box that fields and selects are drawn in.
BoxDecoration _box(BuildContext context, {required bool error}) => BoxDecoration(
  color: context.colors.surface,
  borderRadius: BorderRadius.circular(8),
  border: Border.all(color: error ? context.colors.error : context.colors.line),
);

/// The box around the text of a field, with [hint] in [style] while it is empty.
InputDecoration fieldDecoration(
  BuildContext context, {
  required String? hint,
  required TextStyle style,
  bool hasError = false,
}) {
  final colors = context.colors;
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: color),
  );
  final rest = border(hasError ? colors.error : colors.line);
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: colors.surface,
    hoverColor: Colors.transparent,
    hintText: hint,
    hintStyle: style.copyWith(color: colors.textMuted),
    hintMaxLines: 1,
    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: (_height - style.fontSize! * style.height!) / 2),
    border: rest,
    enabledBorder: rest,
    disabledBorder: rest,
    focusedBorder: border(hasError ? colors.error : colors.accent),
  );
}

/// A text field. The page owns the [value]; the field keeps the cursor.
class AppTextField extends StatefulWidget {
  /// Creates a field. A null [onChanged] disables it.
  const AppTextField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    this.hint,
    this.help,
    this.error,
    this.mono = false,
    this.secret = false,
    this.lines = 1,
    this.digitsOnly = false,
    this.onSubmitted,
  });

  /// The label over it; empty for none, and then [semanticLabel] names it.
  final String label;

  /// Its name for a screen reader when it has no [label].
  final String? semanticLabel;

  /// The text.
  final String value;

  /// Called with each change.
  final ValueChanged<String>? onChanged;

  /// Shown while it is empty.
  final String? hint;

  /// A line under it.
  final String? help;

  /// What is wrong with the text.
  final String? error;

  /// Whether it holds a command, a path or code.
  final bool mono;

  /// Whether the text is hidden until the user asks to see it. It hides again once they leave the field.
  final bool secret;

  /// How many lines high it is.
  final int lines;

  /// Whether it takes only digits.
  final bool digitsOnly;

  /// Called with Enter.
  final ValueChanged<String>? onSubmitted;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_hideAgain);
  }

  void _hideAgain() {
    if (!_focus.hasFocus && !_hidden) setState(() => _hidden = true);
  }

  /// Shows or hides the text. The field gets the focus, so that leaving it hides the text again.
  void _toggle() {
    setState(() => _hidden = !_hidden);
    if (!_hidden) _focus.requestFocus();
  }

  @override
  void didUpdateWidget(AppTextField old) {
    super.didUpdateWidget(old);
    // Only a change from outside, such as Revert, moves the cursor.
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = widget.mono ? monoStyle(context, size: 13) : Theme.of(context).textTheme.bodyMedium!;
    return Labelled(
      label: widget.label,
      help: widget.help,
      error: widget.error,
      child: Semantics(
        label: widget.semanticLabel ?? widget.label,
        child: TextField(
          controller: _controller,
          focusNode: _focus,
          enabled: widget.onChanged != null,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          // Enter leaves the keyboard here: without this the field gives it away, and Tab starts at the top of the window.
          onEditingComplete: _controller.clearComposing,
          obscureText: widget.secret && _hidden,
          autocorrect: false,
          enableSuggestions: !widget.secret && !widget.mono,
          minLines: widget.lines,
          maxLines: widget.lines,
          inputFormatters: [if (widget.digitsOnly) FilteringTextInputFormatter.digitsOnly],
          style: style,
          decoration: fieldDecoration(context, hint: widget.hint, style: style, hasError: widget.error != null)
              .copyWith(
                suffixIconConstraints: const BoxConstraints.tightFor(width: 34, height: 32),
                suffixIcon: widget.secret
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: _hidden ? context.t.common.showValue : context.t.common.hideValue,
                        onPressed: _toggle,
                        icon: LineIconView(LineIcon.eye, color: _hidden ? null : colors.accentText),
                      )
                    : null,
              ),
        ),
      ),
    );
  }
}

/// One value out of a list, in a menu.
class AppSelect<T> extends StatelessWidget {
  /// Creates a select. A null [onChanged] disables it.
  const AppSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.semanticLabel,
    this.hint = '',
    this.help,
    this.error,
  });

  /// The label over it; empty for none, and then [semanticLabel] names it.
  final String label;

  /// Its name for a screen reader when it has no [label].
  final String? semanticLabel;

  /// The value; null when none is chosen.
  final T? value;

  /// The values with their names, in order. A [value] that is not among them shows as itself.
  final Map<T, String> options;

  /// Called with a choice.
  final ValueChanged<T>? onChanged;

  /// Shown while nothing is chosen.
  final String hint;

  /// A line under it.
  final String? help;

  /// What is wrong with the choice.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme.bodyMedium!;
    final enabled = onChanged != null;
    final chosen = value;
    final shown = chosen == null ? hint : options[chosen] ?? '$chosen';
    return Labelled(
      label: label,
      help: help,
      error: error,
      child: LayoutBuilder(
        builder: (context, constraints) => MenuAnchor(
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(colors.surface),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            // As wide as the field, and wider where a name needs it.
            maximumSize: WidgetStatePropertyAll(Size(max(480, constraints.maxWidth), 320)),
            side: WidgetStatePropertyAll(BorderSide(color: colors.line)),
          ),
          menuChildren: [
            for (final MapEntry(:key, :value) in options.entries)
              MenuItemButton(
                onPressed: () => onChanged!(key),
                style: MenuItemButton.styleFrom(
                  minimumSize: Size(constraints.maxWidth, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: text,
                  foregroundColor: colors.text,
                ),
                leadingIcon: LineIconView(
                  LineIcon.check,
                  color: key == chosen ? colors.accentText : Colors.transparent,
                ),
                child: Text(value),
              ),
          ],
          builder: (context, menu, _) => Semantics(
            button: true,
            enabled: enabled,
            label: semanticLabel ?? label,
            value: shown,
            excludeSemantics: true,
            onTap: enabled ? menu.open : null,
            child: InkWell(
              onTap: enabled ? () => menu.isOpen ? menu.close() : menu.open() : null,
              borderRadius: BorderRadius.circular(8),
              child: Ink(
                padding: const EdgeInsetsDirectional.only(start: 14, end: 9, top: 6, bottom: 6),
                decoration: _box(context, error: error != null),
                child: ConstrainedBox(
                  // Without the padding and the lines around it.
                  constraints: const BoxConstraints(minHeight: _height - 14),
                  child: Row(
                    spacing: 6,
                    children: [
                      Expanded(
                        child: Text(
                          shown,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.copyWith(color: chosen == null || !enabled ? colors.textMuted : null),
                        ),
                      ),
                      const LineIconView(LineIcon.down),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small whole number with a button on each side.
class AppStepper extends StatelessWidget {
  /// Creates a stepper from [min] to [max]. A null [onChanged] disables it.
  const AppStepper({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999,
    this.step = 1,
    this.help,
    this.error,
  });

  /// The label over it.
  final String label;

  /// The number.
  final int value;

  /// Called with the next number.
  final ValueChanged<int>? onChanged;

  /// The least it goes to.
  final int min;

  /// The most it goes to.
  final int max;

  /// How far one click goes.
  final int step;

  /// A line under it.
  final String? help;

  /// What is wrong with the number.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = context.t.common;
    Widget button(String sign, String name, int next) {
      final possible = onChanged != null && (next < value ? value > min : value < max);
      return IconButton(
        tooltip: name,
        onPressed: possible ? () => onChanged!(next.clamp(min, max)) : null,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 26, height: 26),
        style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: Text(
          sign,
          style: text.titleMedium!.copyWith(
            fontWeight: FontWeight.w400,
            height: 1,
            color: possible ? null : context.colors.textMuted.withValues(alpha: 0.5),
          ),
          textScaler: TextScaler.noScaling,
        ),
      );
    }

    return Labelled(
      label: label,
      help: help,
      error: error,
      child: Semantics(
        container: true,
        label: label,
        value: '$value',
        child: DecoratedBox(
          decoration: _box(context, error: error != null),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              button('−', t.less(name: label), value - step),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 26),
                child: ExcludeSemantics(
                  child: Text('$value', textAlign: TextAlign.center, style: text.labelLarge),
                ),
              ),
              button('+', t.more(name: label), value + step),
            ],
          ),
        ),
      ),
    );
  }
}

/// Puts controls beside each other, as many per line as fit when each gets at least [minWidth].
class FieldGrid extends StatelessWidget {
  /// Creates the grid.
  const FieldGrid({super.key, required this.children, this.minWidth = 200});

  /// The controls in reading order.
  final List<Widget> children;

  /// The narrowest a control gets, at the normal text size.
  final double minWidth;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Larger text needs wider controls, or the labels break inside a word.
      final least = MediaQuery.textScalerOf(context).scale(minWidth);
      final perLine = ((constraints.maxWidth + _gap) / (least + _gap)).floor().clamp(1, children.length);
      final width = (constraints.maxWidth - _gap * (perLine - 1)) / perLine;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          // A hair less, so that rounding never sends the last one to the next line.
          for (final child in children) SizedBox(width: width - 0.01, child: child),
        ],
      );
    },
  );
}
