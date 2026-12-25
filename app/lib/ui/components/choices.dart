import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';
import 'basics.dart';

/// A switch, for a setting that applies at once. The words beside it say what it switches; [label] says it to a screen
/// reader.
class AppSwitch extends StatelessWidget {
  /// Creates a switch. A null [onChanged] disables it.
  const AppSwitch({super.key, required this.label, required this.value, required this.onChanged});

  /// What it switches.
  final String label;

  /// Whether it is on.
  final bool value;

  /// Called with the new state.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: label,
      child: SizedBox(
        width: 40,
        height: 24,
        // The framework's switch is larger, with a margin around it.
        child: OverflowBox(
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: Transform.scale(
            scale: 0.75,
            child: Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              thumbColor: const WidgetStatePropertyAll(Color(0xFFFFFFFF)),
              // With an icon the thumb has one size, on and off.
              thumbIcon: const WidgetStatePropertyAll(Icon(null)),
              trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
              trackColor: WidgetStateProperty.resolveWith((states) {
                final color = states.contains(WidgetState.selected)
                    ? colors.accent
                    : colors.ink.withValues(alpha: 0.35);
                return states.contains(WidgetState.disabled) ? color.withValues(alpha: 0.2) : color;
              }),
            ),
          ),
        ),
      ),
    );
  }
}

/// A checkbox with its label, which is part of the target.
class AppCheckbox extends StatelessWidget {
  /// Creates a checkbox. A null [onChanged] disables it.
  const AppCheckbox(this.label, {super.key, required this.value, required this.onChanged, this.detail});

  /// What it says yes to.
  final String label;

  /// A smaller line under the label.
  final String? detail;

  /// Whether it is ticked.
  final bool value;

  /// Called with the new state.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              FirstLineMark(
                style: text.bodyMedium!,
                child: ExcludeFocus(
                  child: SizedBox.square(
                    dimension: 20,
                    child: Checkbox(
                      value: value,
                      onChanged: onChanged == null ? null : (_) => onChanged!(!value),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      activeColor: colors.accent,
                      checkColor: colors.onAccent,
                      side: BorderSide(color: colors.ink.withValues(alpha: 0.45), width: 1.4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                    ),
                  ),
                ),
              ),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text.bodyMedium!.copyWith(color: onChanged == null ? colors.textMuted : null)),
                    if (detail case final detail?) Text(detail, style: text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A few values side by side, one of them chosen. They wrap when they do not fit.
class AppSegments<T> extends StatelessWidget {
  /// Creates the control. A null [onChanged] disables it.
  const AppSegments({super.key, required this.value, required this.options, required this.onChanged});

  /// The chosen value.
  final T value;

  /// The values with their names, in order.
  final Map<T, String> options;

  /// Called with a choice.
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: colors.ink.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(8)),
      child: Wrap(
        children: [
          for (final MapEntry(key: option, value: name) in options.entries)
            Semantics(
              selected: option == value,
              inMutuallyExclusiveGroup: true,
              child: TextButton(
                onPressed: onChanged == null ? null : () => onChanged!(option),
                style:
                    TextButton.styleFrom(
                      backgroundColor: option == value ? colors.surface : null,
                      foregroundColor: option == value ? colors.text : colors.textMuted,
                      textStyle: Theme.of(context).textTheme.labelLarge,
                      minimumSize: const Size(56, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.standard,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ).copyWith(
                      side: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.focused)
                            ? BorderSide(color: colors.accentText, width: 2)
                            : BorderSide(color: option == value ? colors.line : Colors.transparent),
                      ),
                    ),
                child: Text(name),
              ),
            ),
        ],
      ),
    );
  }
}

/// A box that can be chosen, for a choice that needs more than a word: a forge, a runtime, an isolation level.
class ChoiceBox extends StatelessWidget {
  /// Creates the box around [child]. With a null [onTap] it only shows what is chosen.
  const ChoiceBox({super.key, required this.selected, required this.onTap, required this.child, this.single = false});

  /// Whether it is chosen.
  final bool selected;

  /// Chooses it.
  final VoidCallback? onTap;

  /// What is in it.
  final Widget child;

  /// Whether choosing it takes the choice away from the boxes around it.
  final bool single;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        selected: single ? selected : null,
        checked: single ? null : selected,
        inMutuallyExclusiveGroup: single,
        // The light of the pointer and the keyboard is over the colour of the box.
        child: Material(
          color: selected ? colors.accent.withValues(alpha: 0.1) : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: selected ? colors.accent : colors.line),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9), child: child),
          ),
        ),
      ),
    );
  }
}
