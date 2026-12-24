import 'package:kinhin_schema/kinhin_schema.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../words/common_words.dart';

/// The words of the Isolation page.
extension IsolationText on Translations {
  /// The name of a forge, which is the same in every language.
  String isolationForge(ConfigAccountForge? forge) => switch (forge) {
    ConfigAccountForge.github => 'GitHub',
    ConfigAccountForge.gitlab => 'GitLab',
    ConfigAccountForge.gitea => 'Gitea',
    ConfigAccountForge.forgejo => 'Forgejo',
    ConfigAccountForge.buildkite => 'Buildkite',
    ConfigAccountForge.azuredevops => 'Azure DevOps',
    ConfigAccountForge.bitbucket => 'Bitbucket',
    _ => forge?.raw ?? '',
  };

  /// What more than one runner per VM leads to; null when nothing is shared.
  String? runnerSharingText(IsolationOverview overview) => switch (overview.sharing) {
    RunnerSharing.off => null,
    RunnerSharing.shared => isolation.runners.shared,
    RunnerSharing.strictShared => isolation.runners.strictShared,
    RunnerSharing.heldByAccounts => isolation.runners.heldByAccounts(
      names: [
        for (final account in overview.accountsHoldingRunners) '${account.name} (${isolationForge(account.forge)})',
      ].join(', '),
    ),
    RunnerSharing.heldWithoutMacVm => isolation.runners.heldWithoutMacVm,
  };

  /// What there is to know before gVisor is turned on.
  String gvisorReason({required bool? installed, required bool onMac}) => switch (installed) {
    null => isolation.jobs.gvisorNotChecked.withoutTicks,
    false => onMac ? isolation.jobs.gvisorMissing : isolation.jobs.gvisorMissingMachine,
    true => isolation.jobs.gvisorOff.withoutTicks,
  };

  /// What the coming sandbox would stop a job on the host from doing.
  List<String> hostSandboxBlocks({required bool onMac}) => [
    isolation.host.blocksHooks,
    if (onMac) ...[
      isolation.host.blocksKeys,
      isolation.host.blocksSimulator,
    ] else ...[
      isolation.host.blocksKeysMachine,
      isolation.host.blocksDocker,
    ],
    isolation.host.blocksWrites,
    isolation.host.blocksNetwork,
  ];

  /// The state of the sandbox users in a word or two.
  String sandboxUsersWord(SandboxUsersState state) => switch (state) {
    SandboxUsersState.ready => isolation.users.installed,
    SandboxUsersState.notInstalled => isolation.users.notInstalled,
    SandboxUsersState.needsAttention => isolation.users.needsAttention,
  };
}
