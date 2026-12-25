import 'package:kinhin_schema/kinhin_schema.dart';

import 'private_server.dart';

/// How far a job is kept apart from the machine and from other jobs: `isolation:` in `config.yaml`. From the loosest to
/// the tightest.
enum IsolationMode {
  /// Not at all.
  none,

  /// Several jobs may share a guest.
  shared,

  /// One job per guest. Also what applies where nothing is written.
  strict;

  /// The mode that [name] stands for. A name this version does not know counts as the tightest.
  static IsolationMode? of(String? name) => name == null ? null : values.asNameMap()[name] ?? strict;
}

/// A project or route with a mode of its own.
typedef IsolationOverride = ({bool isRoute, String pattern, IsolationMode mode});

/// An account with its own mode; without one it follows the fleet.
typedef AccountIsolation = ({int index, String name, ConfigAccountForge? forge, IsolationMode? mode});

/// What more than one runner per VM leads to.
enum RunnerSharing {
  /// One runner per VM, so nothing is shared.
  off,

  /// No runner is strict: each VM takes that many.
  shared,

  /// Each strict macOS VM takes that many. Linux VMs and containers take one.
  strictShared,

  /// Some accounts cannot share a strict VM, which holds every VM to one.
  heldByAccounts,

  /// No macOS VM is set up, and strict shares nothing else.
  heldWithoutMacVm,
}

/// What happens to the routes that run on the host.
enum HostRouteIsolation {
  /// There are none, or all of them say `isolation: none`.
  asChosen,

  /// Some say nothing. They run unisolated for now.
  unisolatedForNow,

  /// A route is asked to be strict, which a host cannot do: no host runner starts.
  refused,
}

/// What `config.yaml` says about isolation, by the rules that the daemon applies (`IsolationPolicy`, `StrictSharing` and
/// `HostSandboxMode` in the Swift sources).
final class IsolationOverview {
  /// Reads [config]. [hasTart] is whether the machine can run Tart.
  IsolationOverview(this.config, {required this.hasTart});

  /// The settings.
  final Config config;

  /// Whether the machine can run Tart.
  final bool hasTart;

  /// The fleet's mode; null when none is written, which means strict.
  IsolationMode? get fleetMode => IsolationMode.of(config.isolation);

  /// The projects and routes with a mode of their own.
  late final List<IsolationOverride> overrides = [
    for (final project in _projects)
      if (IsolationMode.of(project.isolation) case final mode?)
        (isRoute: false, pattern: project.pattern ?? '', mode: mode),
    for (final route in _routes)
      if (IsolationMode.of(route.isolation) case final mode?) (isRoute: true, pattern: route.pattern ?? '', mode: mode),
  ];

  /// The accounts, in the order of the file.
  late final List<AccountIsolation> accounts = [
    for (final (index, account) in _accounts.indexed)
      (
        index: index,
        name: '${account.name?.value ?? ''}',
        forge: account.forge,
        mode: IsolationMode.of(account.isolation),
      ),
  ];

  /// The accounts that get no runner, as far as the file alone tells: they are strict, and their server is one that a
  /// strict runner cannot reach. Each has the host of that server. An account with a route to the host is served there.
  late final Map<String, String> refusedServers = {
    for (final account in _accounts)
      if (_needsStrict(account)) '${account.name?.value ?? ''}': ?privateHost(account.instance?.value),
  };

  bool _needsStrict(ConfigAccount account) =>
      _runnerMode(account) == IsolationMode.strict && !_hasHostRoute('${account.scope?.value ?? ''}');

  /// Whether the account called [name] has only strict runners. One that is not in the file would follow the fleet.
  bool needsStrict(String name) {
    final account = _accounts.where((account) => '${account.name?.value ?? ''}' == name).firstOrNull;
    return account == null ? (fleetMode ?? IsolationMode.strict) == IsolationMode.strict : _needsStrict(account);
  }

  /// Whether `shared` for the account called [name] would bring its runners back, when `strict` refuses it for [code];
  /// null when nobody gave one. The daemon refuses nothing it knows to a `shared` account. A code of a newer daemon may
  /// stand for something else, and a project or route that asks for strict keeps the account strict.
  bool canLoosen(String name, IsolationRefusalCode? code) =>
      (code == null || IsolationRefusalCode.known.contains(code)) && !isHeldStrict(name);

  /// Whether a project or a route makes the account called [name] strict, whatever its own level is.
  bool isHeldStrict(String name) => _accounts.any(
    (account) =>
        '${account.name?.value ?? ''}' == name && _runnerMode(account, own: IsolationMode.none) == IsolationMode.strict,
  );

  /// The accounts of the file that get no runner: the [refusedServers], and those that the daemon named in [said]. Its
  /// word is a moment older than the file: an account that is no longer strict got its runners back.
  List<AccountIsolation> refusedAccounts(Set<String> said) => [
    for (final (index, account) in accounts.indexed)
      if (refusedServers.containsKey(account.name) ||
          (said.contains(account.name) && _runnerMode(_accounts[index]) == IsolationMode.strict))
        account,
  ];

  bool _hasHostRoute(String scope) {
    final name = scope.toLowerCase();
    return _hostRoutes
        .map((route) => (route.pattern ?? '').toLowerCase())
        .any((pattern) => pattern == name || pattern.startsWith('$name/') || pattern.startsWith('$name@'));
  }

  /// Whether strict containers are set to run under gVisor.
  bool get gvisor => config.docker?.runtimeSandbox != null;

  /// Whether the runners of a shared Linux guest are sandboxed.
  bool get runnerSandbox => _isOn(config.runnerSandbox);

  /// Whether that has no effect, because every runner is strict and so no guest is shared.
  bool get runnerSandboxIdle => runnerSandbox && _runnerModes.every((mode) => mode == IsolationMode.strict);

  /// The runners asked for in each VM.
  int get runnersPerVm => config.runnersPerVm ?? 1;

  /// The accounts that cannot share a strict VM. One of them is enough to hold all VMs to one runner.
  late final List<AccountIsolation> accountsHoldingRunners = [
    for (final account in accounts)
      if (!_canShareStrictVm(_accounts[account.index])) account,
  ];

  /// What [runnersPerVm] leads to.
  RunnerSharing get sharing {
    if (runnersPerVm <= 1) return RunnerSharing.off;
    if (!_runnerModes.contains(IsolationMode.strict)) return RunnerSharing.shared;
    if (accountsHoldingRunners.isNotEmpty) return RunnerSharing.heldByAccounts;
    final images = [config.baseImage, for (final image in config.images ?? const <ConfigImage>[]) image.baseImage];
    final tart = config.runtimes?.tart?.enabled;
    final tartEnabled = hasTart && (tart == null || _isOn(tart));
    return tartEnabled && images.any((image) => !_isLinux(image))
        ? RunnerSharing.strictShared
        : RunnerSharing.heldWithoutMacVm;
  }

  /// The tasks that run without isolation.
  late final List<String> unisolatedTasks = [
    for (final task in config.tasks ?? const <ConfigTask>[])
      if (task.isolation == ConfigTaskIsolation.none) '${task.name?.value ?? ''}',
  ];

  /// The patterns of the routes that run on the host.
  late final List<String> hostRoutes = [for (final route in _hostRoutes) route.pattern ?? ''];

  /// What happens to them, and for a refusal the route that caused it.
  late final ({HostRouteIsolation isolation, String? route}) hostIsolation = _hostIsolation();

  ({HostRouteIsolation isolation, String? route}) _hostIsolation() {
    var unset = false;
    for (final route in _hostRoutes) {
      final repository = (route.pattern ?? '').split('@').first;
      final mode = IsolationMode.of(route.isolation) ?? _projectMode(repository) ?? fleetMode;
      if (mode == IsolationMode.strict) return (isolation: HostRouteIsolation.refused, route: route.pattern);
      unset = unset || mode != IsolationMode.none;
    }
    return (isolation: unset ? HostRouteIsolation.unisolatedForNow : HostRouteIsolation.asChosen, route: null);
  }

  List<ConfigAccount> get _accounts => config.accounts ?? const [];
  List<ConfigProject> get _projects => config.projects ?? const [];
  List<ConfigRuntimesRoute> get _routes => config.runtimes?.routes ?? const [];
  Iterable<ConfigRuntimesRoute> get _hostRoutes =>
      _routes.where((route) => route.runtime == ConfigRuntimesRouteRuntime.host);

  /// The mode that the instances of each account are built with.
  late final List<IsolationMode> _runnerModes = _accounts.isEmpty
      ? [fleetMode ?? IsolationMode.strict]
      : [for (final account in _accounts) _runnerMode(account)];

  /// An instance can be handed any job of its account, so it is built for the strictest one.
  /// Its [own] level is that of the file, unless another one is given.
  IsolationMode _runnerMode(ConfigAccount account, {IsolationMode? own}) {
    final scope = '${account.scope?.value ?? ''}'.toLowerCase();
    own ??= IsolationMode.of(account.isolation) ?? fleetMode ?? IsolationMode.strict;
    final modes = _isOneRepository(account.forge, scope)
        ? [
            _routeMode(scope) ?? _projectMode(scope) ?? own,
            for (final route in _routes)
              if ((route.pattern ?? '').toLowerCase().startsWith('$scope@')) ?IsolationMode.of(route.isolation),
          ]
        : [own, for (final entry in overrides) entry.mode];
    return modes.reduce((a, b) => a.index > b.index ? a : b);
  }

  /// A GitLab path may name a group, and Buildkite clusters and Azure pools serve several repositories, so those count
  /// as many.
  static bool _isOneRepository(ConfigAccountForge? forge, String scope) =>
      !const {
        ConfigAccountForge.gitlab,
        ConfigAccountForge.buildkite,
        ConfigAccountForge.azuredevops,
      }.contains(forge) &&
      scope.split('/').length == 2;

  IsolationMode? _routeMode(String repository) =>
      IsolationMode.of(_routes.where((route) => route.pattern?.toLowerCase() == repository).firstOrNull?.isolation);

  /// The mode of the project that covers [repository]: the one that names it, else the first for its owner.
  IsolationMode? _projectMode(String repository) {
    final name = repository.toLowerCase();
    final owner = '${name.split('/').first}/*';
    ConfigProject? named(String pattern) =>
        _projects.where((project) => project.pattern?.toLowerCase() == pattern).firstOrNull;
    return IsolationMode.of((named(name) ?? named(owner))?.isolation);
  }

  static bool _canShareStrictVm(ConfigAccount account) => switch (account.forge) {
    ConfigAccountForge.github => account.scaleSet == null,
    ConfigAccountForge.gitea || ConfigAccountForge.forgejo => true,
    _ => false,
  };

  /// Whether [image] is one of the known Linux images for Tart. Another name does not tell what is in it.
  static bool _isLinux(Scalar? image) =>
      RegExp(r'^ghcr\.io/cirruslabs/(ubuntu|debian|fedora):latest(@|$)').hasMatch('${image?.value ?? ''}');

  /// The words are those that YAML takes for true.
  static bool _isOn(Toggle? toggle) =>
      const {'true', 'yes', 'on', 'y'}.contains('${toggle?.value ?? false}'.toLowerCase());
}

/// The accounts that the fleet says get no runner, because `strict` cannot serve them. One that is refused in a part of
/// the fleet only is not among them.
Set<String> accountsRefusedByFleet(FleetStatus? status) => {
  for (final alert in status?.alerts ?? const <FleetStatusAlert>[])
    if (alert.source == 'isolation')
      for (final entry
          in RegExp('^isolation: strict refuses (.*?); jobs').firstMatch(alert.message)?[1]?.split(', ') ??
              const <String>[])
        if (entry.startsWith('accounts.') && !entry.contains(' on ')) entry.substring('accounts.'.length),
};

/// Whether strict sandboxed tasks can run.
enum SandboxUsersState {
  /// They can.
  ready,

  /// The users are not there, and a command installs them.
  notInstalled,

  /// Something is wrong with them.
  needsAttention,
}

/// What the page says about the sandbox users.
extension SandboxUsersReadiness on IsolationUsers {
  /// Whether strict sandboxed tasks can run.
  SandboxUsersState get state {
    if (!installed && fix != null) return SandboxUsersState.notInstalled;
    return ok ? SandboxUsersState.ready : SandboxUsersState.needsAttention;
  }

  /// Everything that stands in the way.
  List<String> get allProblems => installed ? problems : [...problems, ...toolProblems];
}
