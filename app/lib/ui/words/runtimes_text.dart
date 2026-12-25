import 'package:kinhin_schema/kinhin_schema.dart';

import '../../i18n/translations.g.dart';
import '../../models/runtimes/base_images.dart';
import '../../models/runtimes/container_pool_draft.dart';
import '../../models/runtimes/idle_floors.dart';
import '../../models/runtimes/runtime_edits.dart';
import '../../models/runtimes/runtime_settings.dart';
import '../../models/runtimes/strict_sharing.dart';
import '../../schema/host_info.dart';
import 'common_words.dart';

/// The words of the Runtimes page and its sheets.
extension RuntimesText on Translations {
  /// The title of [runtime]'s card.
  String runtimeCardTitle(RuntimeId runtime, HostInfo? host) => runtime != RuntimeId.host
      ? runtimeName(runtime)
      : host?.system == HostSystem.macos
      ? runtimesPage.thisMac
      : runtimesPage.thisMachine;

  /// The name of [runtime] where its card's title is too long: on a route, or for its tool.
  String runtimeShortName(RuntimeId runtime) =>
      runtime == RuntimeId.appleContainer ? runtimesPage.appleContainer : runtimeName(runtime);

  /// The name of [runtime]'s tool.
  String toolName(RuntimeId runtime) => runtime == RuntimeId.tart ? 'tart' : runtimeShortName(runtime);

  /// What is wrong with a number of idle runners.
  String idleProblem(IdleIssue issue, {required bool onMac}) => switch (issue) {
    IdleIssue(floor: IdleFloor.total, :final wanted, :final allowed) =>
      (onMac ? runtimesPage.idle.totalExceedsFleet.call : runtimesPage.idle.totalExceedsFleetMachine.call)(
        total: wanted,
        n: allowed,
      ),
    IdleIssue(limit: IdleLimit.fleet, :final allowed) =>
      onMac ? runtimesPage.idle.exceedsFleet(n: allowed) : runtimesPage.idle.exceedsFleetMachine(n: allowed),
    IdleIssue(limit: IdleLimit.macOsVms, :final allowed) => runtimesPage.idle.macOsLimit(n: allowed),
    IdleIssue(:final allowed) => runtimesPage.idle.exceedsMost(n: allowed),
  };

  /// [idleProblem] with the name of what it is about, for a place far from the number.
  String idleProblemWithName(IdleIssue issue, {required bool onMac}) {
    final runtime = runtimeOfFloor(issue.floor);
    if (runtime == null) return idleProblem(issue, onMac: onMac);
    return runtimesPage.idle.about(
      name: issue.name ?? runtimeName(runtime),
      problem: idleProblem(issue, onMac: onMac),
    );
  }

  /// What several jobs per VM do under strict isolation.
  String strictSharingText(StrictSharing sharing, {required bool onMac}) => switch (sharing) {
    SharesMacOsVms() => runtimesPage.capacity.sharesMacOs,
    NoMacOsVm() => onMac ? runtimesPage.capacity.noMacOsVm : runtimesPage.capacity.noMacOsVmMachine,
    HeldByAccounts(:final accounts) =>
      (onMac ? runtimesPage.capacity.heldByAccounts.call : runtimesPage.capacity.heldByAccountsMachine.call)(
        names: [for (final (name, forge) in accounts) '$name ($forge)'].join(', '),
      ),
  };

  /// Why a reference cannot be a base image.
  String baseImageProblem(BaseImageProblem problem) => switch (problem) {
    BaseImageProblem.empty => runtimesPage.image.problem.empty,
    BaseImageProblem.leadingDash => runtimesPage.image.problem.leadingDash,
    BaseImageProblem.containsSpace => runtimesPage.image.problem.containsSpace,
    BaseImageProblem.badDigest => runtimesPage.image.problem.badDigest,
  };

  /// What is wrong with the form of a container pool.
  String poolProblem(PoolProblem problem, ContainerPoolDraft draft) => switch (problem) {
    PoolProblem.noName => runtimesPage.poolSheet.problem.noName,
    PoolProblem.badName => runtimesPage.poolSheet.problem.badName,
    PoolProblem.takenName => runtimesPage.poolSheet.problem.takenName(name: draft.name.trim()),
    PoolProblem.badCpus => runtimesPage.poolSheet.problem.badCpus,
    PoolProblem.badMemory => runtimesPage.poolSheet.problem.badMemory,
    PoolProblem.badMax => runtimesPage.poolSheet.problem.badMax,
    PoolProblem.badIdle => runtimesPage.poolSheet.problem.badIdle,
    PoolProblem.idleOverMax => runtimesPage.poolSheet.problem.idleOverMax(n: draft.max.trim()),
  };

  /// Why a route for [pattern] cannot be added.
  String routeProblemText(RouteProblem problem, String pattern, {required bool onMac}) => switch (problem) {
    RouteProblem.empty => runtimesPage.addRoute.problem.empty,
    RouteProblem.exists => runtimesPage.addRoute.problem.exists(pattern: pattern.trim()),
    RouteProblem.consent =>
      onMac ? runtimesPage.addRoute.problem.consentMac : runtimesPage.addRoute.problem.consentOther,
    RouteProblem.noRuntime => toolchains.base.none,
  };

  /// What a container pool is and does, one line each. [takesUnmatched] says that it is the default pool now, and
  /// [built] whether its image is there.
  List<String> poolLines(ContainerPool pool, {required bool takesUnmatched, required bool? built}) {
    final t = runtimesPage.pools;
    return [
      runtimesPage.labels(labels: [...pool.labels, pool.marker].join(', ')),
      [
        t.size(cpus: pool.shape.cpus, memory: pool.shape.memoryGb),
        if (pool.max case final max?) t.max(n: max),
        t.minIdle(n: pool.minIdle),
        pool.docker ? t.dockerOn : t.dockerOff,
        if (pool.platform case final platform? when !platform.contains('arm64')) platform,
        if (takesUnmatched) pool.isMarked ? t.takesUnmatched : t.takesUnmatchedFewest,
      ].join(' · '),
      t.image(name: pool.image),
      if (!pool.enabled)
        pool.isMarked ? t.takesNoneMarked : t.takesNone
      else if (built == false)
        t.buildIt(name: pool.name),
    ];
  }
}

/// [share], from 0 to 1, as a percentage.
String percentText(double share) => '${(share * 100).round()}%';
