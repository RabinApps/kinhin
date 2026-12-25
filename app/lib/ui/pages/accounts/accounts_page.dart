import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/accounts_controller.dart';
import '../../../state/accounts_form.dart';
import '../../../state/config_controller.dart';
import '../../../state/isolation_controller.dart';
import '../../components/daemon_banners.dart';
import '../../components/live.dart';
import '../../components/on_mac.dart';
import '../../components/page_layout.dart';
import '../../theme/width_class.dart';
import 'config_problem.dart';
import 'forge_card.dart';
import 'forge_picker.dart';
import 'more_accounts_card.dart';

/// The Accounts page: the forges that kinhin serves, with a card for each, and every other account.
class AccountsPage extends StatelessWidget {
  /// Creates the page.
  const AccountsPage({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => WhileShown(
    // The shell moves the page when the window becomes narrow. This keeps what was typed.
    key: const GlobalObjectKey(AccountsPage),
    controllers: [
      context.read<ConfigController>(),
      context.read<AccountsController>(),
      // Why strict refuses an account. The page does not need it otherwise, so it says nothing when there is no answer.
      context.read<IsolationController>(),
    ],
    child: ChangeNotifierProvider(
      create: (context) => AccountsForm(context.read(), context.read()),
      child: _Page(widthClass),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page(this.widthClass);

  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.accounts;
    final form = context.watch<AccountsForm>();
    final config = context.watch<ConfigController>();
    final accounts = context.watch<AccountsController>();
    final enabled = config.failure == null && accounts.failure == null;
    final loads = config.value?.config != null && accounts.value != null;
    // What was known last stays on screen, greyed, while the daemon does not answer.
    Widget greyed(Widget child) => Opacity(opacity: enabled ? 1 : 0.5, child: child);
    final cards = [
      if (loads)
        for (final account in form.cards) greyed(ForgeCard(form, account, widthClass: widthClass, enabled: enabled)),
      if (loads || config.value?.problem != null)
        greyed(
          MoreAccountsCard(
            loads ? form : null,
            key: const GlobalObjectKey('more accounts'),
            widthClass: widthClass,
            enabled: enabled,
          ),
        ),
    ];
    return PageLayout(
      widthClass: widthClass,
      title: context.t.sections.accounts,
      subtitle: context.onMac ? t.subtitle.mac : t.subtitle.computer,
      banners: [
        ...connectionBanners(context, [config, accounts], widthClass: widthClass),
        ...notAppliedBanner(context, widthClass: widthClass),
        ...configProblemBanner(context, widthClass: widthClass),
        if (loads) greyed(ForgePicker(form, enabled: enabled)),
      ],
      columns: _columns(cards),
    );
  }

  /// The cards in reading order, over as many columns as the window has.
  List<List<Widget>> _columns(List<Widget> cards) {
    final count = min(cards.length, switch (widthClass) {
      WidthClass.extraWide => 3,
      WidthClass.wide => 2,
      _ => 1,
    });
    return [for (var i = 0; i < count; i++) cards.sublist(i * cards.length ~/ count, (i + 1) * cards.length ~/ count)];
  }
}
