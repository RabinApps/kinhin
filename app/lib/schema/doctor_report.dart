/// What `kinhin doctor` finds on the daemon's machine, for the Health and Isolation panes. A check that this machine has
/// no use for is null.
final class DoctorReport {
  /// Creates the report.
  const DoctorReport({
    required this.host,
    required this.toolchainCache,
    this.ready = false,
    this.checklist = const [],
    this.commandLineTools,
    this.tart,
    this.baseImage,
    this.appleContainer,
    this.docker,
    this.dockerAvailability,
    this.images,
    this.unusedImages,
    this.capacity,
    this.diskPressure,
    this.security,
    this.sandbox,
    this.storage = const [],
    this.registryCache,
  });

  /// The machine.
  final HostCheck host;

  /// Whether everything on the [checklist] is done and every account has its token: `ready` in `kinhin doctor --json`.
  final bool ready;

  /// What must be in place before jobs can run: `checks` in `kinhin doctor --json`.
  final List<ChecklistItem> checklist;

  /// Apple's Command Line Tools.
  final ToolCheck? commandLineTools;

  /// Tart.
  final ToolCheck? tart;

  /// The configured `base_image`, only when there is something to say about it.
  final BaseImageCheck? baseImage;

  /// Apple container, when the config uses it.
  final RuntimeCheck? appleContainer;

  /// Docker, when the config uses it.
  final RuntimeCheck? docker;

  /// Whether Docker could be used, when the config does not use it.
  final DockerAvailability? dockerAvailability;

  /// The disk space that images take, one line in the daemon's words.
  final String? images;

  /// The unused images and how to remove them, one line in the daemon's words.
  final String? unusedImages;

  /// How much fits on the machine; null when the config does not load.
  final CapacityCheck? capacity;

  /// Why new instances are held for lack of disk space, in the daemon's words; null when there is enough.
  final String? diskPressure;

  /// The network and the walls between jobs.
  final SecurityCheck? security;

  /// The sandbox engine; null when nothing in the config uses it.
  final SandboxCheck? sandbox;

  /// The cache of toolchains.
  final ToolchainCacheCheck toolchainCache;

  /// The folders that the config places somewhere else.
  final List<StorageCheck> storage;

  /// The cache of Docker Hub images; null when it is off.
  final RegistryCacheCheck? registryCache;
}

/// One thing that must be in place before jobs can run.
final class ChecklistItem {
  /// Creates the item.
  const ChecklistItem({required this.title, required this.ok, required this.detail});

  /// What it is, in the daemon's words.
  final String title;

  /// Whether it is in place.
  final bool ok;

  /// What was found, in the daemon's words.
  final String detail;
}

/// The size of the machine.
final class HostCheck {
  /// Creates the check.
  const HostCheck({required this.cores, required this.memoryGb, required this.freeDiskGb, required this.arm64});

  /// Its cores.
  final int cores;

  /// Its memory.
  final int memoryGb;

  /// Its free disk space.
  final int freeDiskGb;

  /// Whether the processor is an ARM one: on a Mac, Apple silicon.
  final bool arm64;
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

/// Whether Docker could be used.
final class DockerAvailability {
  /// Creates the check.
  const DockerAvailability({required this.installed, required this.supported, this.reason});

  /// Whether it is installed.
  final bool installed;

  /// Whether it can run here.
  final bool supported;

  /// Why it cannot run here.
  final String? reason;
}

/// How much fits on the machine.
final class CapacityCheck {
  /// Creates the check.
  const CapacityCheck({required this.vms, required this.jobSlots, required this.limit, required this.fits});

  /// The instances that fit.
  final int vms;

  /// The jobs that fit.
  final int jobSlots;

  /// What runs out first.
  final String limit;

  /// Whether at least one instance fits.
  final bool fits;
}

/// The network and the walls between jobs.
final class SecurityCheck {
  /// Creates the check.
  const SecurityCheck({
    required this.ok,
    required this.softnetEnabled,
    required this.softnetRequired,
    required this.softnetInstalled,
    required this.sharedCacheWritable,
    required this.runnerSandbox,
    this.sharedGuests = const [],
    this.unisolated = const [],
    this.warnings = const [],
    this.fix,
  });

  /// Whether nothing is wrong.
  final bool ok;

  /// Whether every runner VM boots behind Softnet.
  final bool softnetEnabled;

  /// Whether some VM needs Softnet.
  final bool softnetRequired;

  /// Whether Softnet is installed.
  final bool softnetInstalled;

  /// Whether a job can write to the cache that all jobs read.
  final bool sharedCacheWritable;

  /// Whether each runner of a shared Linux guest has a sandbox.
  final bool runnerSandbox;

  /// The accounts whose runners share a guest and can read each other's credentials.
  final List<String> sharedGuests;

  /// The routes and tasks that run on the machine without isolation.
  final List<String> unisolated;

  /// Warnings in the daemon's words.
  final List<String> warnings;

  /// The command that installs Softnet.
  final String? fix;
}

/// Whether the sandbox engine works.
final class SandboxCheck {
  /// Creates the check.
  const SandboxCheck({required this.ok, required this.parts, this.fix});

  /// Whether all its parts work.
  final bool ok;

  /// Each part's name with its version, or with what is wrong.
  final Map<String, String> parts;

  /// How to repair it.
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
