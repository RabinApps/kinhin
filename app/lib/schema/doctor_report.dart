import 'package:kinhin_schema/kinhin_schema.dart';

/// What `kinhin doctor` finds on the daemon's machine, for the Health and Isolation panes: the daemon's [reply], and the
/// parts that no daemon has in its reply yet. A part that is null does not apply to this machine, unless [skips] says
/// that nobody looked at it.
final class DoctorReport {
  /// Creates the report.
  const DoctorReport(
    this.reply, {
    this.commandLineTools,
    this.tart,
    this.baseImage,
    this.appleContainer,
    this.images,
    this.unusedImages,
    this.network,
    this.toolchainCache,
    this.storage = const [],
    this.registryCache,
  });

  /// The daemon's answer to `doctor`. Its `ready` and `checks` say nothing about what [skips].
  final DoctorReply reply;

  /// Whether the daemon did not check [part].
  bool skips(DoctorPart part) => reply.notChecked.contains(part.raw);

  /// What the daemon's list of checks says about Apple container: its program, kernel and images. It is empty when the
  /// config does not use it.
  Iterable<DoctorReplyCheck> get containerChecks => reply.checks.where((check) => check.id.startsWith('container-'));

  /// What the daemon's list of checks says about Tart: its program, Softnet and the images of the VMs. It is empty when the
  /// config does not use it, or when the daemon has the sections [tart] and [baseImage].
  Iterable<DoctorReplyCheck> get tartChecks => tart == null
      ? reply.checks.where((check) => _tart.contains(check.id) || check.id.startsWith(_namedImage))
      : const [];

  static const _tart = {'tart', 'tart-rollback', 'softnet', 'image'};

  /// The start of the ids of the checks for the images under `images:`.
  static const _namedImage = 'image-';

  /// Apple's Command Line Tools.
  final ToolCheck? commandLineTools;

  /// Tart.
  final ToolCheck? tart;

  /// The configured `base_image`, only when there is something to say about it.
  final BaseImageCheck? baseImage;

  /// Apple container, when the config uses it.
  final RuntimeCheck? appleContainer;

  /// The disk space that images take, one line in the daemon's words.
  final String? images;

  /// The unused images and how to remove them, one line in the daemon's words.
  final String? unusedImages;

  /// The network of the runner VMs, and what jobs share. The rest of what weakens isolation is in [reply].
  final NetworkCheck? network;

  /// The cache of toolchains.
  final ToolchainCacheCheck? toolchainCache;

  /// The folders that the config places somewhere else.
  final List<StorageCheck> storage;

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

/// Whether a tool works.
final class ToolCheck {
  /// Creates the check.
  const ToolCheck({required this.ok, required this.state, this.version, this.fix});

  /// Whether it works.
  final bool ok;

  /// Its state or what is wrong with it, in the daemon's words.
  final String state;

  /// Its version.
  final String? version;

  /// The command that repairs it.
  final String? fix;
}

/// The image that macOS VMs are made from.
final class BaseImageCheck {
  /// Creates the check.
  const BaseImageCheck({required this.ok, required this.reference, required this.warning, this.fix});

  /// Whether it can be used.
  final bool ok;

  /// Its name.
  final String reference;

  /// What to know about it.
  final String warning;

  /// How to repair it.
  final String? fix;
}

/// Whether a container runtime is ready for jobs.
final class RuntimeCheck {
  /// Creates the check.
  const RuntimeCheck({required this.ok, required this.image, required this.imageFound, this.fix, this.note});

  /// Whether it works.
  final bool ok;

  /// The image of its runners.
  final String image;

  /// Whether that image is on the machine.
  final bool imageFound;

  /// What is wrong and how to repair it.
  final String? fix;

  /// What else to know about it, such as how it was installed.
  final String? note;
}

/// The network of the runner VMs, and what jobs share.
final class NetworkCheck {
  /// Creates the check.
  const NetworkCheck({
    required this.softnetEnabled,
    required this.softnetRequired,
    required this.softnetInstalled,
    required this.sharedCacheWritable,
    this.sharedGuests = const [],
    this.fix,
  });

  /// Whether every runner VM boots behind Softnet.
  final bool softnetEnabled;

  /// Whether some VM needs Softnet.
  final bool softnetRequired;

  /// Whether Softnet is installed.
  final bool softnetInstalled;

  /// Whether a job can write to the cache that all jobs read.
  final bool sharedCacheWritable;

  /// The accounts whose runners share a guest and can read each other's credentials.
  final List<String> sharedGuests;

  /// The command that installs Softnet.
  final String? fix;
}

/// The cache of toolchains.
final class ToolchainCacheCheck {
  /// Creates the check.
  const ToolchainCacheCheck({required this.usable, required this.bytes, this.sharedButEmpty = false});

  /// Whether it can be used.
  final bool usable;

  /// Its size.
  final int bytes;

  /// Whether the runners get it although nothing is in it.
  final bool sharedButEmpty;
}

/// One folder that the config places somewhere else.
final class StorageCheck {
  /// Creates the check.
  const StorageCheck({required this.key, required this.path, required this.ok, this.mount, this.problem, this.fix});

  /// Its key in `config.yaml`.
  final String key;

  /// Where it is.
  final String path;

  /// Whether it can be used.
  final bool ok;

  /// The volume it is on.
  final String? mount;

  /// What is wrong with it.
  final String? problem;

  /// How to repair it.
  final String? fix;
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

/// What came of giving this build access to the stored tokens again.
final class CredentialRepair {
  /// Creates the outcome.
  const CredentialRepair({
    this.environmentMode = false,
    this.total = 0,
    this.restored = 0,
    this.blocked = const [],
    this.gone = const [],
    this.verified = false,
  });

  /// Whether the tokens come from environment variables, so there is nothing to repair.
  final bool environmentMode;

  /// The tokens that are stored.
  final int total;

  /// The tokens that can be read.
  final int restored;

  /// The accounts whose token still cannot be read.
  final List<String> blocked;

  /// The accounts whose token was removed in the meantime.
  final List<String> gone;

  /// Whether a new process read the tokens too. Only that shows that the access stays.
  final bool verified;
}
