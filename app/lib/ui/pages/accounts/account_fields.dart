import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/accounts_form.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/on_mac.dart';
import '../../theme/colors.dart';
import 'accounts_words.dart';

/// Whether a card or row of [width] has room for the server, the token and the button on one line.
bool hasRoomForLine(BuildContext context, double width) => width >= MediaQuery.textScalerOf(context).scale(480);

/// The line that says what is with [account].
class AccountStatusLine extends StatelessWidget {
  /// Creates the line.
  const AccountStatusLine(this.account, {super.key});

  /// The account.
  final AccountForm account;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      context.t.accountStatus(account, onMac: context.onMac),
      style: Theme.of(context).textTheme.bodySmall!.copyWith(color: accountStatusColor(context.colors, account.status)),
    ),
  );
}

/// Where the user pastes the token of [account]. A stored one shows as dots, since it never comes back.
class TokenField extends StatelessWidget {
  /// Creates the field.
  const TokenField(this.account, {super.key, required this.label, required this.enabled});

  /// The account.
  final AccountForm account;

  /// The label over it; empty for none.
  final String label;

  /// Whether the user can type.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppTextField(
      label: label,
      semanticLabel: t.accounts.card.tokenOf(name: t.accountName(account)),
      value: account.token,
      hint: account.hasToken ? '••••••••••••' : t.accounts.card.pasteToken(forge: t.forgeName(account.forge)),
      secret: true,
      onChanged: enabled && !account.isChecking ? (token) => account.token = token : null,
      onSubmitted: (_) => account.connect(),
    );
  }
}

/// Sends the pasted token: Connect, or Replace when there is one.
class ConnectButton extends StatelessWidget {
  /// Creates the button.
  const ConnectButton(this.account, {super.key, required this.enabled});

  /// The account.
  final AccountForm account;

  /// Whether the user can use it.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final label = account.hasToken ? t.accounts.card.replace : t.accounts.card.connect;
    return AppButton(
      label,
      semanticLabel: t.common.about(action: label, name: t.accountName(account)),
      kind: ButtonKind.primary,
      onPressed: enabled && !account.isChecking ? account.connect : null,
    );
  }
}
