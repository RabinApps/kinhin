import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/account_status.dart';
import '../../../state/accounts_form.dart';
import '../../theme/colors.dart';
import '../../words/common_words.dart';
import 'token_needs.dart';

/// The words of the Accounts page. The setup wizard uses them too.
extension AccountsWords on Translations {
  /// A forge's name. A forge that this version does not know keeps the daemon's name for it.
  String forgeName(ForgeId forge) => switch (forge) {
    ForgeId.github => 'GitHub',
    ForgeId.gitlab => 'GitLab',
    ForgeId.gitea => 'Gitea',
    ForgeId.forgejo => 'Forgejo',
    ForgeId.buildkite => 'Buildkite',
    ForgeId.azuredevops => 'Azure DevOps',
    ForgeId.bitbucket => 'Bitbucket',
    _ => forge.raw,
  };

  /// What [forge] calls the thing an account serves.
  String scopeLabel(ForgeId forge) => switch (forge) {
    ForgeId.gitlab => accounts.scopeLabel.gitlab,
    ForgeId.buildkite => accounts.scopeLabel.buildkite,
    ForgeId.azuredevops => accounts.scopeLabel.azuredevops,
    ForgeId.bitbucket => accounts.scopeLabel.bitbucket,
    _ => accounts.scopeLabel.repository,
  };

  /// How to write it.
  String scopeHint(ForgeId forge) => switch (forge) {
    ForgeId.gitlab => accounts.scopeHint.gitlab,
    ForgeId.buildkite => accounts.scopeHint.buildkite,
    ForgeId.azuredevops => accounts.scopeHint.azuredevops,
    ForgeId.bitbucket => accounts.scopeHint.bitbucket,
    _ => accounts.scopeHint.repository,
  };

  /// An example of a server's address.
  String serverHint(ForgeId forge) => switch (forge) {
    ForgeId.github => accounts.serverHint.github,
    ForgeId.gitlab => accounts.serverHint.gitlab,
    ForgeId.azuredevops => accounts.serverHint.azuredevops,
    _ => accounts.serverHint.gitea,
  };

  /// The name of [account]: its forge for a forge's own account.
  String accountName(AccountForm account) => account.isMain ? forgeName(account.forge) : account.name;

  /// Which part of the connection to [forge] to repair, in the user's language. Null when the daemon has no [code], or
  /// one that says nothing of the kind: then only its own words do.
  String? probeText(ForgeProbeCode? code, String forge) {
    final t = accounts.status.probe;
    return switch (code) {
      ForgeProbeCode.unreachable => t.unreachable(forge: forge),
      ForgeProbeCode.tokenRefused => t.tokenRefused(forge: forge),
      ForgeProbeCode.missingPermission => t.missingPermission(forge: forge),
      ForgeProbeCode.notFound => t.notFound(forge: forge),
      ForgeProbeCode.rateLimited => t.rateLimited(forge: forge),
      ForgeProbeCode.serverError => t.serverError(forge: forge),
      ForgeProbeCode.insecureAddress => t.insecureAddress,
      _ => null,
    };
  }

  /// The line of [account].
  String accountStatus(AccountForm account, {required bool onMac}) {
    final t = accounts.status;
    final forge = forgeName(account.forge);
    return switch (account.status) {
      NotConnected() => account.isMain ? t.notConnected : t.noToken,
      TokenStored() => onMac ? t.stored.mac : t.stored.computer,
      StoreLocked(:final problem) => onMac ? t.locked.mac(reason: problem) : t.locked.computer(reason: problem),
      NeedsServer() => t.needsServer(forge: forge),
      NeedsToken() => t.needsToken,
      NeedsScope() => t.needsScope(field: scopeLabel(account.forge)),
      CheckingToken() => t.checking,
      TokenRefused(:final reason, :final code) => switch (probeText(code, forge)) {
        final repair? => '$repair\n$reason',
        null => t.refused(
          reason: reason,
          needs: tokenNeeds(account.forge, scope: account.scope, server: account.server).summary,
        ),
      },
      Connected(:final visible) => t.connected(n: visible),
      TokenChecked(:final check, :final code) => [if (!check.ok) ?probeText(code, forge), check.message].join('\n'),
      TokenNotInUse(:final reason) => t.notInUse(reason: reason),
      NowServing(:final scope) when account.forge == ForgeId.github => t.serving(scope: scope),
      NowServing(:final scope) => t.servingOn(scope: scope, forge: forge),
      TokenNotSaved(:final failure) => t.tokenNotSaved(reason: failureReason(failure)),
      NotSaved(:final failure) => t.notSaved(reason: failureReason(failure)),
      NotRemoved(:final failure) => t.notRemoved(reason: failureReason(failure)),
    };
  }

  /// The line under "Add an account".
  String listStatus(ListStatus status) {
    final t = accounts.more;
    return switch (status) {
      AccountAdded(:final name) => t.added(name: name),
      AccountRemoved(:final name) => t.removed(name: name),
      TokenLeft(:final failure) => accounts.status.notRemoved(reason: failureReason(failure)),
      AddNeedsServer(:final forge) => t.needsServer(forge: forgeName(forge)),
      NameTaken(:final name) => t.notAdded(reason: t.nameTaken(name: name)),
      NotAdded(:final failure) => t.notAdded(reason: failureReason(failure)),
    };
  }
}

/// The colour of an account's line; null for one that is neither good nor bad.
Color? accountStatusColor(KinhinColors colors, AccountStatus status) => switch (status) {
  NotConnected() || TokenStored() || CheckingToken() => null,
  NeedsServer() || NeedsToken() || NeedsScope() || TokenNotInUse() => colors.warn,
  Connected() || NowServing() => colors.ok,
  TokenChecked(:final check) => check.ok ? colors.ok : colors.error,
  _ => colors.error,
};

/// The colour of the line under "Add an account".
Color? listStatusColor(KinhinColors colors, ListStatus status) => switch (status) {
  AccountAdded() => colors.ok,
  AccountRemoved() => null,
  _ => colors.error,
};
