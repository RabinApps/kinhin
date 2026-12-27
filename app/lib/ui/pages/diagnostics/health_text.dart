import 'package:kinhin_schema/kinhin_schema.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../schema/doctor_report.dart';
import '../../words/common_words.dart';
import '../../words/doctor_words.dart';
import 'diagnostics_text.dart';

/// One check as the page shows it.
final class CheckView {
  /// Creates the view.
  const CheckView(this.title, this.details, {required this.ok, this.warning, this.command});

  /// What was checked.
  final String title;

  /// What was found and how to repair it, one line each.
  final List<String> details;

  /// Whether it is as it should be; null when nobody looked.
  final bool? ok;

  /// What to know about it although it works.
  final String? warning;

  /// What to type in a terminal to repair it, where the app cannot.
  final String? command;
}

/// The words of the checks. They follow the rows of `DiagnosticsModel` in the SwiftUI app.
extension HealthText on Translations {
  /// The rows of the Health card. [imageNotice] is what the fleet says about the images of projects.
  List<CheckView> healthChecks(DoctorReport report, {required bool onMac, String? imageNotice}) {
    final t = diagnostics.checks;
    final DoctorReply(
      :host,
      :docker,
      :dockerAvailability,
      :hostRuntime,
      :capacity,
      :diskPressure,
      :security,
      :blockedTasks,
      :tart,
      :tartBaseImage,
      :container,
      :imageTotalGb,
      :imagePrune,
      :storage,
      :install,
    ) = report.reply;
    final skipped = skippedParts(report, onMac: onMac);
    return [
      _host(host, onMac: onMac),
      if (install != null) _install(install),
      // Why there is no fleet, in the daemon's words.
      for (final check in report.reply.checks)
        if (check.id == 'daemon' && !check.ok) _inItsWords(check),
      for (final check in report.otherProblems) _inItsWords(check),
      for (final check in report.reply.checks)
        if (check.id == 'clt') CheckView(t.clt, [check.detail.withoutTicks], ok: check.ok),
      if (tart != null) _tart(tart, report.reply.checks),
      for (final check in report.tartChecks) _inItsWords(check),
      // One that is pinned and there has nothing to say.
      if (tartBaseImage case DoctorReplyTartBaseImage(:final ok, :final reference, :final fix, :final warning)
          when !ok || warning != null)
        CheckView(
          t.baseImage,
          [
            [reference, ?fix].join(' — '),
          ],
          ok: ok,
          warning: warning,
        ),
      if (container != null) _container(container),
      for (final check in report.containerChecks) _inItsWords(check),
      if (docker != null)
        CheckView(
          t.docker,
          _runtime(docker.image, found: docker.imageFound, fix: docker.fix, missing: t.dockerImageMissing),
          ok: docker.ok,
          warning: docker.note,
        )
      else
        CheckView(t.docker, [_availability(dockerAvailability, onMac: onMac)], ok: dockerAvailability.supported),
      if (hostRuntime != null)
        CheckView(
          t.parts.hostRuntime,
          [
            hostRuntime.routes.join(', '),
            // Only the missing agent has a command; else it is the reason.
            if (hostRuntime.state != 'missing') ?hostRuntime.fix,
          ],
          command: hostRuntime.state == 'missing' ? hostRuntime.fix : null,
          ok: hostRuntime.ok,
          warning: hostRuntime.warning,
        ),
      if (imageTotalGb != null)
        CheckView(t.images, [
          [for (final MapEntry(key: runtime, value: size) in imageTotalGb.entries) '$runtime ${_gigabytes(size)}']
              .join(' · '),
        ], ok: true),
      if (imagePrune case DoctorReplyImagePrune(:final count, :final reclaimGb, :final command))
        CheckView(
          t.unusedImages,
          [if (reclaimGb == null) '$count' else t.unusedImagesDetail(count: count, size: _gigabytes(reclaimGb))],
          ok: true,
          command: command,
        ),
      if (capacity != null)
        CheckView(t.capacity, [
          (onMac ? t.capacityDetail.call : t.capacityDetailMachine.call)(
            vms: capacity.maxConcurrent,
            slots: capacity.jobSlots,
            limit: capacity.bindingConstraint,
          ),
        ], ok: capacity.fits),
      for (final check in report.roomChecks) _inItsWords(check),
      if (diskPressure != null)
        CheckView(t.diskPressure, [
          t.diskPressureDetail(
            free: diskPressure.freeGb,
            runtime: diskPressure.runtime,
            disk: diskPressure.instanceDiskGb,
            reserve: diskPressure.reserveGb,
          ),
        ], ok: false),
      if (security != null)
        CheckView(
          t.isolation,
          [
            if (_softnet(security) case final softnet?)
              switch (softnet) {
                _Softnet.missing => t.softnetMissing(fix: _softnetFix),
                _Softnet.on => t.softnetOn,
                _Softnet.strictOnly => t.softnetStrict,
                _Softnet.off => t.softnetOff,
              }
            else if (security.ok && security.warnings.isEmpty)
              t.isolationFine,
            if (security.refusedAccounts.isNotEmpty) t.isolationRefused(names: security.refusedAccounts.join(', ')),
          ],
          ok: security.ok,
          warning: security.warnings.isEmpty ? null : security.warnings.join('\n'),
        ),
      if (blockedTasks.isNotEmpty)
        CheckView(t.blockedTasks, [
          for (final task in blockedTasks) t.blockedTask(name: task.name, problem: task.problem),
        ], ok: false),
      if (report.reply.toolchainCache case DoctorReplyToolchainCache(:final totalBytes, :final sharedWithRunners))
        if (sharedWithRunners && totalBytes == 0)
          CheckView(t.toolchainCache, [t.cachedEmpty(size: fileSize(totalBytes))], ok: false)
        else
          CheckView(t.toolchainCache, [t.cached(size: fileSize(totalBytes))], ok: true),
      for (final folder in storage?.paths ?? const <DoctorReplyStoragePath>[]) _storage(folder),
      if (report.registryCache case final cache?) _registryCache(cache),
      if (imageNotice case final notice? when notice.isNotEmpty) CheckView(t.projectImages, [notice], ok: true),
      if (skipped.isNotEmpty) CheckView(t.notChecked, [t.notCheckedDetail(names: skipped.join(', '))], ok: null),
    ];
  }

  /// The rows of the Isolation pane. [unisolatedTasks] are the tasks of `config.yaml` that run without isolation: the
  /// daemon names only routes.
  List<CheckView> isolationChecks(DoctorReport report, {required bool onMac, List<String> unisolatedTasks = const []}) {
    final t = diagnostics.posture;
    final none = diagnostics.health.none;
    final DoctorReply(:security, :sandbox, :hostRuntime) = report.reply;
    final sharing = report.sharing;
    CheckView skipped(String title) => CheckView(title, [t.notChecked], ok: null);
    final softnet = security == null ? null : _softnet(security);
    final looked = security != null || report.skips(DoctorPart.security);
    final unisolated = {
      ...?security?.isolation.unisolated,
      for (final route in hostRuntime?.routes ?? const <String>[]) 'route $route',
      ...unisolatedTasks,
    };
    return [
      if (softnet != null)
        CheckView(
          'Softnet',
          [
            switch (softnet) {
              _Softnet.missing => t.softnetMissing,
              _Softnet.on => t.softnetOn,
              _Softnet.strictOnly => t.softnetStrict,
              _Softnet.off => t.softnetOff,
            },
          ],
          ok: softnet == _Softnet.on,
          command: softnet == _Softnet.missing ? _softnetFix : null,
        )
      // It is a part of Tart.
      else if (onMac && looked)
        skipped('Softnet'),
      if (sandbox != null)
        CheckView(
          t.engine,
          [sandbox.checks.map((check) => '${check.name}: ${check.detail}').join(' · ')],
          ok: sandbox.ok,
          warning: sandbox.fix,
        )
      else if (report.skips(DoctorPart.sandbox))
        skipped(t.engine)
      else
        CheckView(t.engine, [t.engineUnused], ok: true),
      if (report.reply.sandboxUser case final found?)
        _sandboxUsers(found)
      else if (onMac && report.skips(DoctorPart.sandboxUsers))
        skipped(diagnostics.checks.parts.sandboxUsers),
      if (sharing != null)
        CheckView(t.sharedGuests, [
          if (sharing.guests.isEmpty) none else t.sharedGuestsDetail(names: sharing.guests.join(', ')),
        ], ok: sharing.guests.isEmpty)
      else if (looked)
        skipped(t.sharedGuests),
      if (security != null)
        CheckView(t.unisolated, [if (unisolated.isEmpty) none else unisolated.join(', ')], ok: unisolated.isEmpty)
      else if (looked)
        skipped(t.unisolated),
      if (sharing != null)
        CheckView(t.sharedCache, [
          if (sharing.cacheWritable) t.sharedCacheWritable else t.sharedCacheSafe,
        ], ok: !sharing.cacheWritable)
      else if (looked)
        skipped(t.sharedCache),
      if (security != null)
        CheckView(t.runnerSandbox, [if (security.isolation.runnerSandbox) t.runnerSandboxOn else t.off], ok: true)
      else if (looked)
        skipped(t.runnerSandbox),
      // Only the sandbox of a Mac was attacked.
      CheckView(t.hostileSuite, [onMac ? t.hostileSuiteDetail : t.hostileSuiteNotRun], ok: false),
    ];
  }

  /// The line under the Keychain button after a repair.
  String repairOutcome(CredentialRepairReply repair) {
    final t = diagnostics.keychain;
    if (repair.environmentMode) return t.environment;
    if (repair.total == 0) return t.empty;
    final (count, total, names) = (repair.restored, repair.total, repair.blocked.join(', '));
    return [
      switch ((repair.verified, repair.blocked.isEmpty)) {
        (true, true) => t.restored(count: count, total: total),
        (true, false) => t.blocked(count: count, total: total, names: names),
        (false, true) => t.unverified(count: count, total: total),
        (false, false) => t.unverifiedBlocked(count: count, total: total, names: names),
      },
      if (repair.gone.isNotEmpty) t.gone(names: repair.gone.join(', ')),
    ].join(' ');
  }

  /// The titles and details of `checks` are the daemon's own.
  CheckView _inItsWords(DoctorReplyCheck check) => CheckView(check.title, [check.detail.withoutTicks], ok: check.ok);

  /// The macOS users of strict sandboxed tasks: the `task user` line of `kinhin doctor`.
  CheckView _sandboxUsers(DoctorReplySandboxUser found) {
    final t = diagnostics.posture;
    final IsolationUsers(:users, :installed, :ok, :allProblems, :fix) = found.status;
    return CheckView(
      diagnostics.checks.parts.sandboxUsers,
      [
        if (ok)
          t.usersInstalled(n: users.length)
        else if (installed)
          t.usersBroken
        else
          found.required ? t.usersNeeded : isolation.users.notInstalled,
        if (!ok) ...allProblems,
      ],
      command: ok ? null : fix,
      // Nobody needs those that are not there.
      ok: ok ? true : (installed || found.required ? false : null),
      warning: ok && allProblems.isNotEmpty ? allProblems.join('\n') : null,
    );
  }

  CheckView _host(DoctorReplyHost host, {required bool onMac}) {
    final t = diagnostics.checks;
    final describe = switch ((onMac, host.arm64)) {
      (false, _) => t.hostOther,
      (true, true) => t.hostArm,
      (true, false) => t.hostIntel,
    };
    return CheckView(t.host, [
      describe(cores: host.logicalCores, memory: host.memoryGb, disk: host.freeDiskGb),
    ], ok: true);
  }

  /// The section says more than the check, except about a Tart that is not there.
  CheckView _tart(DoctorReplyTart tart, List<DoctorReplyCheck> checks) {
    final t = diagnostics.checks;
    final missing = checks.where((check) => check.id == 'tart' && !check.ok).firstOrNull?.detail;
    return CheckView(
      t.tart,
      [if (tart.ok) t.healthy else tart.reason ?? missing ?? tart.state],
      ok: tart.ok,
      command: tart.repairCommands.firstOrNull,
    );
  }

  CheckView _container(DoctorReplyContainer container) {
    final t = diagnostics.checks;
    final DoctorReplyContainer(:ok, :image, :imageFound, :fix, :state) = container;
    return CheckView(
      t.container,
      [
        if (!ok)
          fix ?? state
        else if (imageFound)
          t.imageReady(image: image)
        else
          t.containerImageMissing(image: image),
      ],
      ok: ok && imageFound,
      // While it does not work, this is the reason.
      command: ok ? fix : null,
    );
  }

  List<String> _runtime(
    String image, {
    required bool found,
    required String? fix,
    required String Function({required Object image}) missing,
  }) => [
    if (fix != null)
      fix
    // A runtime without its image is not ready, so it does not say so.
    else if (found)
      diagnostics.checks.imageReady(image: image),
    if (!found) missing(image: image),
  ];

  String _availability(DoctorReplyDockerAvailability docker, {required bool onMac}) {
    final t = diagnostics.checks;
    return switch (docker) {
      DoctorReplyDockerAvailability(:final reason?) =>
        onMac ? t.dockerUnsupportedMac(reason: reason) : t.dockerUnsupportedMachine(reason: reason),
      DoctorReplyDockerAvailability(installed: true) => t.dockerNotEnabled,
      _ => t.dockerNotInstalled,
    };
  }

  CheckView _storage(DoctorReplyStoragePath storage) {
    final t = diagnostics.checks;
    final DoctorReplyStoragePath(:path, mountPoint: mount, :problem, :fix) = storage;
    return CheckView(t.storage(key: storage.key), [
      if (storage.ok)
        mount == null ? t.storageOk(path: path) : t.storageOn(path: path, mount: mount)
      else if (problem == null)
        t.storageUnusable(path: path)
      else ...[
        t.storageProblem(path: path, problem: problem),
        if (fix != null) t.fix(command: fix),
      ],
    ], ok: storage.ok);
  }

  /// The copy of kinhin that the daemon runs. What is wrong with it is advice in the daemon's words.
  CheckView _install(DoctorReplyInstall install) => CheckView(
    diagnostics.checks.parts.install,
    ['${install.version} · ${install.source}', install.path],
    ok: true,
    warning: install.warnings.isEmpty ? null : install.warnings.join('\n'),
  );

  CheckView _registryCache(RegistryCacheCheck cache) {
    final t = diagnostics.checks;
    final broken = cache.brokenEntries;
    return CheckView(t.hubCache, [
      switch (cache) {
        RegistryCacheCheck(running: true, :final address?) => t.hubRunningAt(address: address),
        RegistryCacheCheck(running: true) => t.hubRunning,
        RegistryCacheCheck(:final problem?) => t.hubProblem(reason: problem),
        _ => t.hubIdle,
      },
      if (cache.bytes case final bytes?)
        t.hubCached(size: fileSize(bytes), folder: cache.folder)
      else
        t.hubEmpty(folder: cache.folder),
      if (cache.ttl ?? cache.wantedTtl case final ttl?) ttl == '0h' ? t.hubTtlOff : t.hubTtl(time: ttl),
      if (cache case RegistryCacheCheck(:final ttl?, :final wantedTtl?) when ttl != wantedTtl)
        t.hubTtlNext(time: wantedTtl),
      if (broken == 0) t.hubIntact,
      if (broken != null && broken > 0) ...[
        t.hubBroken(count: broken),
        if (cache.brokenExamples.isNotEmpty) t.hubExamples(names: cache.brokenExamples.join(', ')),
      ],
    ], ok: broken == null || broken == 0);
  }
}

/// How far Softnet keeps the runner VMs apart.
enum _Softnet { missing, on, strictOnly, off }

/// Null when the daemon has no VMs to say it of.
_Softnet? _softnet(DoctorReplySecurity security) => switch (security) {
  DoctorReplySecurity(softnetEnabled: null) => null,
  DoctorReplySecurity(softnetRequired: true, softnetInstalled: false) => _Softnet.missing,
  DoctorReplySecurity(softnetEnabled: true) => _Softnet.on,
  DoctorReplySecurity(softnetRequired: true) => _Softnet.strictOnly,
  _ => _Softnet.off,
};

/// Installs Tart with Softnet.
const _softnetFix = 'kinhin setup repair tart';

/// A size that the daemon rounds down.
String _gigabytes(int size) => size > 0 ? '$size GB' : '<1 GB';
