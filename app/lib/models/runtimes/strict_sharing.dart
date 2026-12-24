import 'package:kinhin_schema/kinhin_schema.dart';

import 'base_images.dart';
import 'runtime_settings.dart';

/// What more than one job per VM does under `isolation: strict`.
sealed class StrictSharing {
  const StrictSharing();
}

/// The macOS VMs are shared; everything else takes one job.
final class SharesMacOsVms extends StrictSharing {
  /// Creates the answer.
  const SharesMacOsVms();
}

/// Some accounts cannot share a strict VM, which holds the whole fleet at one job each.
final class HeldByAccounts extends StrictSharing {
  /// Creates the answer.
  const HeldByAccounts(this.accounts);

  /// Those accounts: the name and the forge.
  final List<(String, String)> accounts;
}

/// There is no macOS VM to share.
final class NoMacOsVm extends StrictSharing {
  /// Creates the answer.
  const NoMacOsVm();
}

/// What [settings] mean for jobs that share a VM; null when each has its own, or no runner is strict.
StrictSharing? strictSharing(RuntimeSettings settings) {
  final accounts = settings.config.accounts ?? const <ConfigAccount>[];
  if (settings.runnersPerVm <= 1) return null;
  final fleet = settings.config.isolation ?? _strict;
  if (accounts.isEmpty ? fleet != _strict : !accounts.any((account) => _isStrict(account, settings))) return null;
  final holding = [
    for (final account in accounts)
      if (!_canShare(account)) ('${account.name?.value ?? ''}', account.forge?.raw ?? ''),
  ];
  if (holding.isNotEmpty) return HeldByAccounts(holding);
  final hasMacOs =
      settings.tartEnabled &&
      (!settings.tartRunsLinux || settings.images.any((image) => !ImageCatalog.isTartLinux(image.baseImage)));
  return hasMacOs ? const SharesMacOsVms() : const NoMacOsVm();
}

const _strict = 'strict';

/// The runners of these forges can work side by side as users of one VM. Those of a GitHub scale set cannot.
bool _canShare(ConfigAccount account) => switch (account.forge?.raw) {
  'github' => account.scaleSet == null,
  'gitea' || 'forgejo' => true,
  _ => false,
};

/// Whether the runners of [account] must be strict. An account of one repository asks what counts for it; any other can
/// be handed every repository's jobs, so each rule in the file can tighten it.
bool _isStrict(ConfigAccount account, RuntimeSettings settings) {
  final scope = '${account.scope?.value ?? ''}'.toLowerCase();
  final own = account.isolation ?? settings.config.isolation ?? _strict;
  final projects = settings.config.projects ?? const <ConfigProject>[];
  // A path in GitLab can be a group with many projects.
  if (scope.split('/').length != 2 || account.forge?.raw == 'gitlab') {
    return own == _strict ||
        projects.any((project) => project.isolation == _strict) ||
        settings.routes.any((route) => route.isolation == _strict);
  }
  String? ofRepository;
  for (final project in projects) {
    if (project.pattern?.toLowerCase() == scope) ofRepository = project.isolation;
  }
  for (final route in settings.routes) {
    if (route.pattern.toLowerCase() == scope) ofRepository = route.isolation ?? ofRepository;
  }
  return (ofRepository ?? own) == _strict ||
      settings.routes.any((route) => route.pattern.toLowerCase().startsWith('$scope@') && route.isolation == _strict);
}
