import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../theme/colors.dart';
import 'line_icon.dart';
import 'selectable.dart';
import 'words.dart';

/// How much a button stands out.
enum ButtonKind {
  /// Most buttons.
  plain,

  /// The one thing to do next.
  primary,

  /// Removes something.
  danger,
}

/// The design's button. It is as wide as its label and grows with the text size.
///
/// While it is disabled it keeps the keyboard's place: a button that saves is disabled until that is done, and the next
/// Return must not press the button beside it.
class AppButton extends StatefulWidget {
  /// Creates a button. A null [onPressed] disables it.
  const AppButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = ButtonKind.plain,
    this.small = false,
    this.icon,
    this.semanticLabel,
    this.busy = false,
    bool? isDefault,
  }) : isDefault = isDefault ?? kind == ButtonKind.primary;

  /// What it does.
  final String label;

  /// Does it.
  final VoidCallback? onPressed;

  /// How much it stands out.
  final ButtonKind kind;

  /// Whether it is in a row, where it is lower.
  final bool small;

  /// Whether Return presses it in a sheet or dialog. A primary button is one without being told.
  final bool isDefault;

  /// Before the label.
  final LineIcon? icon;

  /// What a screen reader says in place of [label], where the label alone does not say what the button is about: the
  /// "Delete" of one row among many is "Delete vm-a1".
  final String? semanticLabel;

  /// Whether what it does is under way: it turns a spinner, and waits for no other press as [onPressed] is null then.
  final bool busy;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  final _focus = FocusNode();

  /// Has the focus in place of the disabled button.
  final _place = FocusNode(skipTraversal: true);

  @override
  void didUpdateWidget(AppButton old) {
    super.didUpdateWidget(old);
    final (was, now) = (old.onPressed != null, widget.onPressed != null);
    final from = now ? _place : _focus;
    if (was == now || !from.hasPrimaryFocus) return;
    // After this build, in which a button that is disabled gives its focus away.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (now ? _focus : _place).requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _place.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final AppButton(:kind, :small, :icon, :onPressed) = widget;
    final (fill, text) = switch (kind) {
      ButtonKind.plain => (colors.ink.withValues(alpha: 0.06), colors.text),
      ButtonKind.primary => (colors.accent, colors.onAccent),
      ButtonKind.danger => (colors.error.withValues(alpha: 0.12), colors.error),
    };
    final (rest, ring) = kind == ButtonKind.primary
        ? (BorderSide.none, colors.text)
        : (BorderSide(color: colors.line), colors.accentText);
    final button = TextButton(
      focusNode: _focus,
      onPressed: onPressed,
      style:
          TextButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: text,
            disabledForegroundColor: colors.textMuted,
            disabledBackgroundColor: colors.ink.withValues(alpha: 0.04),
            textStyle: Theme.of(context).textTheme.labelLarge,
            // An icon is higher than the words, and does not make the button higher.
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: (small ? 5 : 7) - (icon == null ? 0 : 1)),
            minimumSize: Size(0, small ? 28 : 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused) ? BorderSide(color: ring, width: 2) : rest,
            ),
          ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (widget.busy)
            SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.textMuted,
                semanticsLabel: context.t.common.working,
              ),
            ),
          if (icon case final icon?) LineIconView(icon, color: onPressed == null ? colors.textMuted : text),
          Flexible(
            child: Text(widget.label, semanticsLabel: widget.semanticLabel, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
    return Focus(focusNode: _place, includeSemantics: false, child: button);
  }
}

/// A word in a tinted pill. [color] tints it; without one it is neutral.
class AppBadge extends StatelessWidget {
  /// Creates a badge.
  const AppBadge(this.label, {super.key, this.color});

  static const _padding = 3.0;

  /// The word.
  final String label;

  /// Its colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: _padding),
      decoration: BoxDecoration(
        color: color?.withValues(alpha: 0.14) ?? colors.ink.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Text(label, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: color ?? colors.textMuted)),
    );
  }
}

/// A coloured dot. The words beside it carry the meaning.
class StatusDot extends StatelessWidget {
  /// Creates a dot.
  const StatusDot(this.color, {super.key});

  /// Its colour.
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 8,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}

/// A dot or a checkbox beside a text that may have several lines: on the middle of the first one, at every text size.
class FirstLineMark extends StatelessWidget {
  /// Creates the place of [child] beside a text in [style], which is followed by an [AppBadge] when it [hasBadge].
  const FirstLineMark({super.key, required this.style, this.hasBadge = false, required this.child});

  /// The style of the first line.
  final TextStyle style;

  /// Whether a badge makes that line higher.
  final bool hasBadge;

  /// The mark.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double heightOf(TextStyle style) => scaler.scale(style.fontSize!) * style.height!;
    final badge = hasBadge ? heightOf(Theme.of(context).textTheme.labelMedium!) + 2 * AppBadge._padding : 0.0;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: math.max(heightOf(style), badge)),
      child: Align(widthFactor: 1, heightFactor: 1, child: child),
    );
  }
}

/// The grey box of one instance or job inside a card.
class RowBox extends StatelessWidget {
  /// Creates a row around [child]; [highlighted] tints it, and a click on it does [onTap].
  const RowBox({super.key, required this.child, this.highlighted = false, this.onTap, this.pointerOnly = false});

  /// What is in the row.
  final Widget child;

  /// Whether it stands out from the rows around it.
  final bool highlighted;

  /// Does what a click on the row does.
  final VoidCallback? onTap;

  /// Whether the keyboard and a screen reader pass over [onTap], because something in the row does the same.
  final bool pointerOnly;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: SizedBox(width: double.infinity, child: child),
    );
    final corners = BorderRadius.circular(8);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: highlighted ? context.colors.accent.withValues(alpha: 0.1) : context.colors.surfaceMuted,
        borderRadius: corners,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                canRequestFocus: !pointerOnly,
                excludeFromSemantics: pointerOnly,
                borderRadius: corners,
                child: content,
              ),
      ),
    );
  }
}

/// A line of small text under or between the parts of a card, which can be selected. [color] marks a warning or an error.
class Note extends StatelessWidget {
  /// Creates a note.
  const Note(this.text, {super.key, this.color});

  /// The text. It is never shortened.
  final String text;

  /// The warning, error or OK colour; muted without one.
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Selectable(
      child: Words(text, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: color)),
    ),
  );
}

/// A bar that is [share] full, from 0 to 1.
class ShareBar extends StatelessWidget {
  /// Creates the bar in [color], or in the accent.
  const ShareBar(this.share, {super.key, required this.label, this.color});

  /// How full it is.
  final double share;

  /// What it measures, for a screen reader.
  final String label;

  /// The colour of the full part.
  final Color? color;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: share,
    semanticsLabel: label,
    minHeight: 6,
    borderRadius: BorderRadius.circular(3),
    color: color ?? context.colors.accent,
    backgroundColor: context.colors.ink.withValues(alpha: 0.1),
  );
}
