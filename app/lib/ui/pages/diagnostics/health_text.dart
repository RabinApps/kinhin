import '../../../i18n/translations.g.dart';
import '../../../schema/doctor_report.dart';
import 'diagnostics_text.dart';

/// One check as the page shows it.
final class CheckView {
  /// Creates the view.
  const CheckView(this.title, this.details, {required this.ok, this.warning});

  /// What was checked.
  final String title;

  /// What was found and how to repair it, one line each.
  final List<String> details;

  /// Whether it is as it should be.
  final bool ok;

  /// What to know about it although it works.
  final String? warning;
}

/// The words of the checks. They follow the rows of `DiagnosticsModel` in the SwiftUI app.
extension HealthText on Translations {
  /// The rows of the Health card. [imageNotice] is what the fleet says about the images of projects.
  List<CheckView> healthChecks(DoctorReport report, {required bool onMac, String? imageNotice}) {
    final t = diagnostics.checks;
    return [
      _host(report.host, onMac: onMac),
      if (report.commandLineTools case final tools?)
        CheckView(t.clt, [
          [tools.state, ?tools.version].join(' · '),
          if (!tools.ok) ?tools.fix,
        ], ok: tools.ok),
      if (report.tart case final tart?)
        CheckView(t.tart, [
          [if (tart.ok) t.healthy else tart.state, ?tart.version].join(' · '),
          if (tart.fix case final fix?) t.fix(command: fix),
        ], ok: tart.ok),
      if (report.baseImage case final image?)
        CheckView(
          t.baseImage,
          [
            [image.reference, ?image.fix].join(' — '),
          ],
          ok: image.ok,
          warning: image.warning,
        ),
      if (report.appleContainer case final runtime?)
        CheckView(t.container, _runtime(runtime, t.containerImageMissing), ok: runtime.ok, warning: runtime.note),
      if (report.docker case final runtime?)
        CheckView(t.docker, _runtime(runtime, t.dockerImageMissing), ok: runtime.ok, warning: runtime.note)
      else if (report.dockerAvailability case final docker?)
        CheckView(t.docker, [_availability(docker, onMac: onMac)], ok: docker.supported),
      if (report.images case final images?) CheckView(t.images, [images], ok: true),
      if (report.unusedImages case final images?) CheckView(t.unusedImages, [images], ok: true),
      if (report.capacity case final capacity?)
        CheckView(t.capacity, [
          t.capacityDetail(vms: capacity.vms, slots: capacity.jobSlots, limit: capacity.limit),
        ], ok: capacity.fits),
      if (report.diskPressure case final pressure?) CheckView(t.diskPressure, [pressure], ok: false),
      if (report.security case final security?)
        CheckView(
          t.isolation,
          [
            switch (_softnet(security)) {
              _Softnet.missing => t.softnetMissing(fix: security.fix ?? 'install softnet'),
              _Softnet.on => t.softnetOn,
              _Softnet.strictOnly => t.softnetStrict,
              _Softnet.off => t.softnetOff,
            },
          ],
          ok: security.ok,
          warning: security.warnings.isEmpty ? null : security.warnings.join('\n'),
        ),
      CheckView(t.toolchainCache, [
        if (report.toolchainCache.sharedButEmpty)
          t.cachedEmpty(size: fileSize(report.toolchainCache.bytes))
        else
          t.cached(size: fileSize(report.toolchainCache.bytes)),
      ], ok: report.toolchainCache.usable),
      for (final storage in report.storage) _storage(storage),
      if (report.registryCache case final cache?) _registryCache(cache),
      if (imageNotice case final notice? when notice.isNotEmpty) CheckView(t.projectImages, [notice], ok: true),
    ];
  }

  /// The rows of the Isolation pane.
  List<CheckView> isolationChecks(DoctorReport report) {
    final t = diagnostics.posture;
    final none = diagnostics.health.none;
    final security = report.security;
    final softnet = security == null ? null : _softnet(security);
    return [
      if (security != null)
        CheckView(
          'Softnet',
          [
            switch (softnet!) {
              _Softnet.missing => t.softnetMissing,
              _Softnet.on => t.softnetOn,
              _Softnet.strictOnly => t.softnetStrict,
              _Softnet.off => t.softnetOff,
            },
          ],
          ok: softnet == _Softnet.on && security.softnetInstalled,
          warning: security.fix,
        ),
      if (report.sandbox case final sandbox?)
        CheckView(
          t.engine,
          [sandbox.parts.entries.map((part) => '${part.key}: ${part.value}').join(' · ')],
          ok: sandbox.ok,
          warning: sandbox.fix,
        )
      else
        CheckView(t.engine, [t.engineUnused], ok: true),
      if (security != null) ...[
        CheckView(t.sharedGuests, [
          if (security.sharedGuests.isEmpty) none else t.sharedGuestsDetail(names: security.sharedGuests.join(', ')),
        ], ok: security.sharedGuests.isEmpty),
        CheckView(t.unisolated, [
          if (security.unisolated.isEmpty) none else security.unisolated.join(', '),
        ], ok: security.unisolated.isEmpty),
        CheckView(t.sharedCache, [
          if (security.sharedCacheWritable) t.sharedCacheWritable else t.sharedCacheSafe,
        ], ok: !security.sharedCacheWritable),
        CheckView(t.runnerSandbox, [if (security.runnerSandbox) t.runnerSandboxOn else t.off], ok: true),
      ],
      CheckView(t.hostileSuite, [t.hostileSuiteDetail], ok: false),
    ];
  }

  /// The line under the Keychain button after a repair.
  String repairOutcome(CredentialRepair repair) {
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

  CheckView _host(HostCheck host, {required bool onMac}) {
    final t = diagnostics.checks;
    final describe = switch ((onMac, host.arm64)) {
      (false, _) => t.hostOther,
      (true, true) => t.hostArm,
      (true, false) => t.hostIntel,
    };
    return CheckView(t.host, [describe(cores: host.cores, memory: host.memoryGb, disk: host.freeDiskGb)], ok: true);
  }

  List<String> _runtime(RuntimeCheck runtime, String Function({required Object image}) missing) => [
    if (runtime.fix case final fix?)
      fix
    // A runtime without its image is not ready, so it does not say so.
    else if (runtime.imageFound)
      diagnostics.checks.imageReady(image: runtime.image),
    if (!runtime.imageFound) missing(image: runtime.image),
  ];

  String _availability(DockerAvailability docker, {required bool onMac}) {
    final t = diagnostics.checks;
    return switch (docker) {
      DockerAvailability(:final reason?) =>
        onMac ? t.dockerUnsupportedMac(reason: reason) : t.dockerUnsupportedMachine(reason: reason),
      DockerAvailability(installed: true) => t.dockerNotEnabled,
      _ => t.dockerNotInstalled,
    };
  }

  CheckView _storage(StorageCheck storage) {
    final t = diagnostics.checks;
    final StorageCheck(:path, :mount, :problem, :fix) = storage;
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

_Softnet _softnet(SecurityCheck security) => switch (security) {
  SecurityCheck(softnetRequired: true, softnetInstalled: false) => _Softnet.missing,
  SecurityCheck(softnetEnabled: true) => _Softnet.on,
  SecurityCheck(softnetRequired: true) => _Softnet.strictOnly,
  _ => _Softnet.off,
};
