import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/accounts.dart';
import '../../../state/accounts_form.dart';
import '../../components/app_dialog.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/line_icon.dart';
import '../../theme/colors.dart';
import 'accounts_words.dart';

/// Asks, and then removes [account] with its token. One with nothing saved goes without a question.
Future<void> removeAccount(BuildContext context, AccountsForm form, AccountForm account) async {
  final t = context.t.accounts.removal;
  final sure =
      !account.hasSomethingSaved ||
      await confirmDanger(
        context,
        title: t.title(name: context.t.accountName(account)),
        message: t.message,
        confirm: t.confirm,
      );
  if (sure) await form.remove(account);
}

/// "Where does your code live?": the forges to serve, any number of them.
class ForgePicker extends StatelessWidget {
  /// Creates the picker on [form].
  const ForgePicker(this.form, {super.key, required this.enabled});

  /// What is picked.
  final AccountsForm form;

  /// Whether the user can pick.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t.accounts.picker;
    final text = Theme.of(context).textTheme;
    void toggle(ForgeId forge) {
      final card = form.cards.where((card) => card.forge == forge).firstOrNull;
      card == null ? form.pick(forge) : removeAccount(context, form, card).ignore();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(t.title, style: text.labelLarge!.copyWith(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 2),
        Text(t.hint, style: text.bodySmall),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final forge in ForgeId.known)
              ForgeChip(forge, selected: form.isPicked(forge), onTap: enabled ? () => toggle(forge) : null),
          ],
        ),
      ],
    );
  }
}

/// One forge in the picker.
class ForgeChip extends StatelessWidget {
  /// Creates the chip.
  const ForgeChip(this.forge, {super.key, required this.selected, required this.onTap});

  /// The forge.
  final ForgeId forge;

  /// Whether it is picked.
  final bool selected;

  /// Picks it, or drops it.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ChoiceBox(
      selected: selected,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (selected)
            SizedBox.square(
              dimension: 16,
              child: FittedBox(child: LineIconView(LineIcon.check, color: colors.accentText)),
            )
          else
            Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: colors.textMuted, width: 1.4),
              ),
            ),
          Flexible(child: Text(context.t.forgeName(forge), style: Theme.of(context).textTheme.labelLarge)),
          if (forge.isExperimental) AppBadge(context.t.accounts.picker.experimental, color: colors.warn),
        ],
      ),
    );
  }
}
