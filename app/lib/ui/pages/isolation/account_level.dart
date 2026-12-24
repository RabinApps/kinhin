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

/// Whether an account of `config.yaml` gets no runner.
bool hasRefusedAccounts(BuildContext context) => switch (_overview(context)) {
  final overview? => refusedAccounts(context, overview).isNotEmpty,
  null => false,
};

/// The file as it is, before the setup is done too. Whether the machine has tart plays no part here.
IsolationOverview? _overview(BuildContext context) =>
    switch (context.select((ConfigController config) => config.value?.draft)) {
      final config? => IsolationOverview(config, hasTart: false),
      null => null,
    };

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
      width: 150,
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
  const RefusalNote(this.overview, this.account, {super.key});

  /// The settings.
  final IsolationOverview overview;

  /// The account.
  final AccountIsolation account;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.accounts;
    final host = overview.refusedServers[account.name];
    return Note([t.refused, if (host != null) t.unreachable(host: host)].join(' '), color: context.colors.warn);
  }
}

/// Says of each refused account that its jobs will wait, and lets the user choose another level for it. Nothing while no
/// account is refused. The Accounts page and the setup wizard show it: there a server is typed that strict cannot serve.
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
      for (final account in refusedAccounts(context, overview))
        if (only == null || account.name == only) account,
    ];
    if (refused.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final account in refused) ...[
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
          RefusalNote(overview, account),
        ],
        Note(t.accounts.trust.withoutTicks),
      ],
    );
  }
}
