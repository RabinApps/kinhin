import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/health_controller.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../components/copy_button.dart';
import '../../components/on_mac.dart';
import '../../components/selectable.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'health_text.dart';

/// A card with checks of the machine, and Re-check.
class CheckCard extends StatelessWidget {
  /// Creates the card.
  const CheckCard({super.key, required this.widthClass, required this.title, required this.checks});

  /// The window's class.
  final WidthClass widthClass;

  /// The title.
  final String title;

  /// The checks; none until the first answer.
  final List<CheckView> checks;

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.health;
    final health = context.watch<HealthController>();
    final recheck = AppButton(t.recheck, small: true, onPressed: health.isChecking ? null : health.check);
    return AppCard(
      widthClass: widthClass,
      title: title,
      subtitle: switch (health.checkedAt) {
        _ when health.isChecking => context.onMac ? t.probingMac : t.probingMachine,
        final at? => '${t.checked(time: TimeOfDay.fromDateTime(at).format(context))} · ${t.whenProbed}',
        null => null,
      },
      trailing: widthClass.isNarrow ? null : recheck,
      children: [
        if (widthClass.isNarrow) Padding(padding: const EdgeInsets.only(top: 8), child: recheck),
        for (final check in checks) _CheckRow(check),
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow(this.check);

  final CheckView check;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    Widget line(String words, {required bool warns}) =>
        Text(words, style: text.bodySmall!.copyWith(color: warns ? colors.warn : null));
    return RowBox(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          FirstLineMark(
            style: text.labelLarge!,
            child: StatusDot(switch (check.ok) {
              true => check.warning == null ? colors.ok : colors.warn,
              false => colors.error,
              null => colors.textMuted,
            }),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // It may hold something to copy.
                Selectable(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(check.title, style: text.labelLarge),
                      if (check.details.isNotEmpty) line(check.details.join('\n'), warns: check.ok == false),
                      if (check.warning case final warning?) line('⚠ $warning', warns: true),
                    ],
                  ),
                ),
                if (check.command case final command?) ...[
                  CodeBox(command),
                  const SizedBox(height: 8),
                  CopyButton(command, name: check.title),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
