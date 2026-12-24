import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../schema/config_file.dart';
import '../../../state/accounts_form.dart';
import '../../../state/config_controller.dart';
import '../../../state/fleet_controller.dart';
import '../../../state/isolation_controller.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/fields.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';

/// The accounts of [overview] that get no runner, by the file and by all that the daemon says.
List<AccountIsolation> refusedAccounts(BuildContext context, IsolationOverview overview) => overview.refusedAccounts({
  ...accountsRefusedByFleet(context.select((FleetController fleet) => fleet.value)),
  ...?context.select((IsolationController isolation) => isolation.value?.refusedAccounts),
});

/// Whether an account of `config.yaml` gets no runner, by all that is known and by what the daemon told [form].
bool hasRefusedAccounts(BuildContext context, AccountsForm form) => switch (_overview(context)) {
  final overview? => _refused(context, overview, form).isNotEmpty,
  null => false,
};

List<AccountIsolation> _refused(BuildContext context, IsolationOverview overview, AccountsForm form) {
  final known = refusedAccounts(context, overview);
  return [
    for (final account in overview.accounts)
      if (known.contains(account) ||
          (form.strictRefusals.containsKey(account.name) && overview.needsStrict(account.name)))
        account,
  ];
}

/// The file as it is, before the setup is done too. Whether the machine has tart plays no part here.
IsolationOverview? _overview(BuildContext context) =>
    switch (context.select((ConfigController config) => config.value?.draft)) {
      final config? => IsolationOverview(config, hasTart: false),
      null => null,
    };

/// Why `strict` refuses the account called [name], by the daemon's last answer.
IsolationRefusedAccount? _refusalOf(BuildContext context, String name) =>
    context.select((IsolationController isolation) => isolation.value?.refusalOf(name));

/// The edit that gives the account [name] the level [mode]; null makes it follow the fleet.
ConfigEdit levelEdit(String name, IsolationMode? mode) =>
    UpdateEntry(ConfigList.accounts, name, {'isolation': mode?.name});

/// Chooses the level of one account.
class LevelPicker extends StatelessWidget {
  /// Creates the picker.
  const LevelPicker(this.account, {super.key, required this.fleetMode, required this.onChanged});

  /// The account.
  final AccountIsolation account;

  /// The fleet's mode; null when none is written.
  final IsolationMode? fleetMode;

  /// Called with the new level; null while nothing can be changed.
  final ValueChanged<IsolationMode?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.accounts;
    final fleet = t.followsFleet(mode: (fleetMode ?? IsolationMode.strict).name);
    return SizedBox(
      width: 170,
      child: AppSelect<IsolationMode?>(
        label: '',
        semanticLabel: t.level(name: account.name),
        hint: fleet,
        value: account.mode,
        options: {null: fleet, for (final mode in IsolationMode.values.reversed) mode: mode.name},
        onChanged: onChanged,
      ),
    );
  }
}

/// That [account] gets no runner, and why when the file tells.
class RefusalNote extends StatelessWidget {
  /// Creates the note.
  const RefusalNote(this.overview, this.account, {super.key, this.reason});

  /// The settings.
  final IsolationOverview overview;

  /// The account.
  final AccountIsolation account;

  /// Why, in the daemon's words when it was asked about the server; null when it was not.
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.accounts;
    final host = overview.refusedServers[account.name];
    final refusal = _refusalOf(context, account.name);
    // The file tells of the server alone, in the user's language. For another reason the daemon has the words.
    final isServer = refusal == null || refusal.code == IsolationRefusalCode.privateServer;
    final why = reason ?? (host != null && isServer ? t.unreachable(host: host) : refusal?.reason);
    return Note(
      [t.refused, ?why, if (overview.isHeldStrict(account.name)) t.overridden].join(' '),
      color: context.colors.warn,
    );
  }
}

/// Says of each refused account that its jobs will wait, and lets the user choose another level where that helps.
/// Nothing while no account is refused. The Accounts page and the setup wizard show it: there a server is typed that
/// strict cannot serve.
class RefusedAccounts extends StatelessWidget {
  /// Creates the notice for the account called [only], or for all.
  const RefusedAccounts(this.form, {super.key, this.only, required this.enabled});

  /// Saves the choice.
  final AccountsForm form;

  /// The name of the only account to speak of; null for all.
  final String? only;

  /// Whether the user can change anything.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation;
    final overview = _overview(context);
    if (overview == null) return const SizedBox.shrink();
    final refused = [
      for (final account in _refused(context, overview, form))
        if (only == null || account.name == only) account,
    ];
    final reasons = form.strictRefusals;
    // Before the account is in the file there is no level to choose. The reason is worth knowing all the same.
    if (reasons[only] case final reason? when overview.accounts.every((account) => account.name != only)) {
      return overview.needsStrict(only!)
          ? Note('${t.accounts.refused} $reason', color: context.colors.warn)
          : const SizedBox.shrink();
    }
    if (refused.isEmpty) return const SizedBox.shrink();
    bool canLoosen(AccountIsolation account) =>
        overview.canLoosen(account.name, _refusalOf(context, account.name)?.code);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final account in refused) ...[
          if (canLoosen(account))
            AppRow(
              title: only == null ? t.accounts.level(name: account.name) : t.levels.title,
              trailing: LevelPicker(
                account,
                fleetMode: overview.fleetMode,
                onChanged: enabled
                    ? (mode) => runAction(
                        context,
                        () => form.edit([levelEdit(account.name, mode)]),
                        failureTitle: t.saveFailed,
                      ).ignore()
                    : null,
              ),
            ),
          RefusalNote(overview, account, reason: reasons[account.name]),
        ],
        if (refused.any(canLoosen)) Note(t.accounts.trust.withoutTicks),
      ],
    );
  }
}
