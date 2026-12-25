import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/accounts.dart';
import '../../../state/account_status.dart';
import '../../../state/accounts_form.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/on_mac.dart';
import '../../theme/width_class.dart';
import '../isolation/account_level.dart';
import 'account_fields.dart';
import 'accounts_words.dart';
import 'combo_field.dart';
import 'forge_picker.dart';
import 'token_needs.dart';
import 'token_needs_panel.dart';

/// The account of one forge: its server, its token, and what it serves. The Accounts page and the setup wizard show it.
class ForgeCard extends StatelessWidget {
  /// Creates the card of [account]. It keeps its fields when it moves to another column.
  ForgeCard(this.form, this.account, {required this.widthClass, required this.enabled})
    : super(key: GlobalObjectKey(account));

  /// The form that the account belongs to.
  final AccountsForm form;

  /// The account.
  final AccountForm account;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the user can change anything.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.accounts.card;
    final forge = account.forge;
    final name = t.forgeName(forge);
    // Its token can only be checked together with a scope.
    final scopeFirst = !forge.listsRepositories;
    final canChoose = enabled && !account.isChecking && (account.hasToken || scopeFirst);
    final hint = forge == ForgeId.github
        ? (words.gitHubHint.mac, words.gitHubHint.computer)
        : (words.hint.mac, words.hint.computer);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = hasRoomForLine(context, constraints.maxWidth - 2 * widthClass.cardPadding);
        final remove = AppButton(
          t.common.remove,
          semanticLabel: t.common.about(action: t.common.remove, name: name),
          small: wide,
          onPressed: enabled && !account.isChecking ? () => removeAccount(context, form, account) : null,
        );
        Widget part(Widget child, {required Key key}) =>
            Flexible(key: key, flex: wide ? 1 : 0, fit: wide ? FlexFit.tight : FlexFit.loose, child: child);
        return AppCard(
          widthClass: widthClass,
          title: name,
          trailing: wide ? remove : null,
          children: [
            AccountStatusLine(account),
            const SizedBox(height: 8),
            Flex(
              direction: wide ? Axis.horizontal : Axis.vertical,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: wide ? CrossAxisAlignment.end : CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (forge.hasServer)
                  part(
                    key: const ValueKey('server'),
                    Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onFocusChange: (focused) => focused ? null : account.commit().ignore(),
                      child: AppTextField(
                        label: words.server,
                        semanticLabel: words.serverOf(forge: name),
                        value: account.server,
                        hint: t.serverHint(forge),
                        // A connected account keeps its server: its token belongs to it.
                        onChanged: enabled && !account.isConnected ? (server) => account.server = server : null,
                        onSubmitted: (_) => account.commit(),
                      ),
                    ),
                  ),
                part(
                  key: const ValueKey('token'),
                  TokenField(account, label: words.token, enabled: enabled),
                ),
                if (wide) ConnectButton(account, enabled: enabled),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 340 : double.infinity),
              child: ComboField(
                label: t.scopeLabel(forge),
                semanticLabel: words.scopeOf(forge: name),
                listLabel: words.showRepositories,
                value: account.scope,
                hint: account.hasToken || scopeFirst ? t.scopeHint(forge) : words.connectFirst,
                options: account.repositories,
                onChanged: canChoose ? (scope) => account.scope = scope : null,
                onCommit: () => account.commit().ignore(),
              ),
            ),
            if (!wide)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ConnectButton(account, enabled: enabled),
                    remove,
                  ],
                ),
              ),
            Note(context.onMac ? hint.$1 : hint.$2),
            RefusedAccounts(form, only: account.name, enabled: enabled && !account.isChecking),
            TokenNeedsPanel(
              t.tokenNeeds(forge, scope: account.scope, server: account.server),
              tokenRefused: switch (account.status) {
                TokenRefused(:final blamesToken) => blamesToken,
                _ => false,
              },
            ),
          ],
        );
      },
    );
  }
}
