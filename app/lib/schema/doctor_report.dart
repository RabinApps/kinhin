import 'package:kinhin_schema/kinhin_schema.dart';

/// What `kinhin doctor` finds on the daemon's machine, for the Health and Isolation panes: the daemon's [reply], and the
/// part that no daemon has in its reply yet. A part that is null does not apply to this machine, unless [skips] says
/// that nobody looked at it.
final class DoctorReport {
  /// Creates the report.
  const DoctorReport(this.reply, {this.registryCache});

  /// The daemon's answer to `doctor`. Its `ready` and `checks` say nothing about what [skips].
  final DoctorReply reply;

  /// Whether the daemon did not check [part].
  bool skips(DoctorPart part) => reply.notChecked.contains(part.raw);

  /// Whether the daemon said how the VMs are kept off the network of the Mac.
  bool get hasSoftnet => reply.security?.softnetEnabled != null;

  /// What the daemon's list of checks says about Apple container. The section of the reply has all of it but the kernel.
  Iterable<DoctorReplyCheck> get containerChecks => reply.checks.where(
    (check) =>
        check.id.startsWith('container-') &&
        !_isScript(check) &&
        (reply.container == null || check.id == 'container-kernel'),
  );

  /// What the daemon's list of checks says about Tart: its program, Softnet and the images of the VMs. What a section of
  /// the reply has is left out.
  Iterable<DoctorReplyCheck> get tartChecks => reply.checks.where(
    (check) => switch (check.id) {
      'tart' || 'tart-rollback' => reply.tart == null,
      'softnet' => !hasSoftnet,
      final id => id == 'image' || (id.startsWith('image-') && !_isScript(check)),
    },
  );

  /// The runners that are too big for this machine.
  Iterable<DoctorReplyCheck> get roomChecks => reply.checks.where((check) => check.id.startsWith('room-'));

  /// The checks that failed and that nothing else on the page is about, such as one that only a newer daemon has. The
  /// Accounts page has those of the tokens.
  Iterable<DoctorReplyCheck> get otherProblems => reply.checks.where((check) => !check.ok && !_hasPlace(check));

  bool _hasPlace(DoctorReplyCheck check) => switch (check.id) {
    'clt' || 'daemon' || 'docker-cli' || 'docker-image' => true,
    'tart' || 'tart-rollback' || 'softnet' || 'image' => true,
    // Then the daemon says it as the reason that there is no fleet.
    'config' => reply.checks.any((other) => other.id == 'daemon' && !other.ok),
    'base-image' => reply.tartBaseImage != null,
    'host-agent' => reply.hostRuntime != null,
    _ when _isScript(check) => false,
    final id when id.startsWith('storage-') => reply.storage != null,
    final id => const ['account-token-', 'container-', 'image-', 'room-'].any(id.startsWith),
  };

  /// Whether [check] is about a provision script of the config: `docker-provision-script`, or `image-provision-script-NAME`.
  static bool _isScript(DoctorReplyCheck check) => check.id.contains('-provision-script');

  /// What jobs share; null when an older daemon left it out. The rest of what weakens isolation is in [reply].
  SharingCheck? get sharing => switch (reply.security) {
    DoctorReplySecurity(
      sharedCacheWritable: final cacheWritable?,
      isolation: DoctorReplySecurityIsolation(sharedGuestsWithoutRunnerUsers: final guests?),
    ) =>
      SharingCheck(cacheWritable: cacheWritable, guests: guests),
    _ => null,
  };

  /// The cache of Docker Hub images; null when it is off.
  final RegistryCacheCheck? registryCache;
}

/// A part of the report that a daemon may name in `notChecked`. The names are those of `kinhin doctor --json`. It may
/// also be one that this app does not know.
extension type const DoctorPart(String raw) {
  /// Whether the alerts can be sent.
  static const alerts = DoctorPart('alerts');

  /// Apple's Command Line Tools.
  static const commandLineTools = DoctorPart('clt');

  /// Apple container.
  static const appleContainer = DoctorPart('container');

  /// Jobs on the machine itself.
  static const hostRuntime = DoctorPart('hostRuntime');

  /// The unused images.
  static const unusedImages = DoctorPart('imagePrune');

  /// The disk space that images take.
  static const images = DoctorPart('imageTotalGB');

  /// How kinhin is installed.
  static const install = DoctorPart('install');

  /// The sandbox engine.
  static const sandbox = DoctorPart('sandbox');

  /// The users that sandboxed tasks run as.
  static const sandboxUsers = DoctorPart('sandboxUser');

  /// The network and the walls between jobs.
  static const security = DoctorPart('security');

  /// The folders that the config places somewhere else.
  static const storage = DoctorPart('storage');

  /// What keeps VMs from the network of the Mac.
  static const softnet = DoctorPart('softnet');

  /// Tart.
  static const tart = DoctorPart('tart');

  /// The configured `base_image`.
  static const baseImage = DoctorPart('tartBaseImage');

  /// The cache of toolchains.
  static const toolchainCache = DoctorPart('toolchainCache');

  /// Whether only a Mac can have it.
  bool get isMacOnly => const {commandLineTools, appleContainer, softnet, tart, baseImage}.contains(this);
}

/// What jobs share.
final class SharingCheck {
  /// Creates the check.
  const SharingCheck({required this.cacheWritable, required this.guests});

  /// Whether a job can write to the cache that all jobs read.
  final bool cacheWritable;

  /// The accounts whose runners share a guest and can read each other's credentials.
  final List<String> guests;
}

/// The cache of Docker Hub images.
final class RegistryCacheCheck {
  /// Creates the check.
  const RegistryCacheCheck({
    required this.running,
    required this.folder,
    this.address,
    this.bytes,
    this.problem,
    this.ttl,
    this.wantedTtl,
    this.brokenEntries,
    this.brokenExamples = const [],
  });

  /// Whether it runs.
  final bool running;

  /// Where its files are.
  final String folder;

  /// Its address while it runs.
  final String? address;

  /// Its size; null when it is empty.
  final int? bytes;

  /// Why it does not run.
  final String? problem;

  /// How long it keeps an image, such as `168h`; `0h` is for ever.
  final String? ttl;

  /// What `config.yaml` says about that; it counts from the next start.
  final String? wantedTtl;

  /// How many of its entries are broken; null when they were not checked.
  final int? brokenEntries;

  /// Some of the broken entries.
  final List<String> brokenExamples;
}
