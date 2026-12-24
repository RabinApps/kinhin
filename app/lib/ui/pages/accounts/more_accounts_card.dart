import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/accounts.dart';
import '../../../state/accounts_form.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../isolation/account_level.dart';
import 'account_fields.dart';
import 'accounts_words.dart';
import 'forge_picker.dart';
import 'token_needs.dart';
import 'token_needs_panel.dart';

/// The accounts beside the forges' own ones, and the form that adds one.
class MoreAccountsCard extends StatelessWidget {
  /// Creates the card. A null [form] means that `config.yaml` does not load.
  const MoreAccountsCard(this.form, {super.key, required this.widthClass, required this.enabled});

  /// The accounts.
  final AccountsForm? form;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the user can change anything.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t.accounts.more;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        if (form case final form?) ...[
          for (final account in form.others) _AccountRow(form, account, enabled: enabled),
          const SizedBox(height: 16),
          _AddAccount(form, enabled: enabled),
        ] else
          Note(t.hidden),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  _AccountRow(this.form, this.account, {required this.enabled}) : super(key: ObjectKey(account));

  final AccountsForm form;
  final AccountForm account;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final server = account.server.isEmpty ? '' : ' @ ${Uri.tryParse(account.server)?.host ?? account.server}';
    return RowBox(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = hasRoomForLine(context, constraints.maxWidth);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${t.forgeName(account.forge)} · ${account.scope}$server',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        AppBadge(account.name),
                      ],
                    ),
                  ),
                  AppButton(
                    t.common.remove,
                    semanticLabel: t.common.about(action: t.common.remove, name: account.name),
                    small: true,
                    onPressed: enabled && !account.isChecking ? () => removeAccount(context, form, account) : null,
                  ),
                ],
              ),
              AccountStatusLine(account),
              Flex(
                direction: wide ? Axis.horizontal : Axis.vertical,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: wide ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Flexible(
                    flex: wide ? 1 : 0,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 420 : double.infinity),
                      child: TokenField(account, label: '', enabled: enabled),
                    ),
                  ),
                  ConnectButton(account, enabled: enabled),
                ],
              ),
              RefusedAccounts(form, only: account.name, enabled: enabled && !account.isChecking),
            ],
          );
        },
      ),
    );
  }
}

class _AddAccount extends StatelessWidget {
  const _AddAccount(this.form, {required this.enabled});

  final AccountsForm form;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final words = t.accounts.more;
    final forge = form.newForge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(words.add, style: Theme.of(context).textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        FieldGrid(
          minWidth: 190,
          children: [
            AppSelect<ForgeId>(
              label: words.forge,
              value: forge,
              options: {for (final forge in ForgeId.known) forge: t.forgeName(forge)},
              onChanged: enabled ? (forge) => form.newForge = forge : null,
            ),
            AppTextField(
              label: words.name,
              value: form.newName,
              hint: words.nameHint,
              onChanged: enabled ? (name) => form.newName = name : null,
            ),
            AppTextField(
              label: t.scopeLabel(forge),
              value: form.newScope,
              hint: t.scopeHint(forge),
              onChanged: enabled ? (scope) => form.newScope = scope : null,
            ),
            if (forge.hasServer)
              AppTextField(
                label: t.accounts.card.server,
                value: form.newServer,
                hint: t.serverHint(forge),
                onChanged: enabled ? (server) => form.newServer = server : null,
              ),
          ],
        ),
        TokenNeedsPanel(t.tokenNeeds(forge, scope: form.newScope, server: form.newServer), startsOpen: false),
        const SizedBox(height: 12),
        AppButton(words.addButton, onPressed: enabled && form.canAdd ? form.add : null),
        if (form.listStatus case final status?)
          Semantics(
            liveRegion: true,
            child: Note(t.listStatus(status), color: listStatusColor(context.colors, status)),
          ),
      ],
    );
  }
}
