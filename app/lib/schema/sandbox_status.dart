/// A program the sandbox needs.
final class EngineCheck {
  /// Creates the answer.
  const EngineCheck({required this.name, required this.ok, required this.detail, this.minimum});

  /// Its name.
  final String name;

  /// Whether it can be used.
  final bool ok;

  /// The version found, or why it cannot be used, in the daemon's words.
  final String detail;

  /// The oldest version that works; null when that does not matter.
  final String? minimum;
}

/// One of the macOS users that strict sandboxed tasks run as.
final class SandboxUser {
  /// Creates the answer.
  const SandboxUser({required this.name, required this.uid, required this.busy});

  /// Its name.
  final String name;

  /// Its number.
  final int uid;

  /// Whether a run holds it now.
  final bool busy;
}

/// The macOS users of `kinhin sandbox setup`.
final class SandboxUsers {
  /// Creates the answer.
  const SandboxUsers({
    required this.installed,
    required this.ok,
    this.users = const [],
    this.problems = const [],
    this.toolProblems = const [],
    this.fix,
    this.perTaskUsers,
  });

  /// Whether they are there.
  final bool installed;

  /// Whether they can be used.
  final bool ok;

  /// The users.
  final List<SandboxUser> users;

  /// What is wrong with them, in the daemon's words. When they are installed it includes [toolProblems].
  final List<String> problems;

  /// The programs that a sandbox user could not run, in the daemon's words.
  final List<String> toolProblems;

  /// The command that installs or repairs them; null when no command helps.
  final String? fix;

  /// Whether each task can have a new user of its own; null when that was not checked.
  final bool? perTaskUsers;
}

/// What a sandboxed task may do under one `profile:`.
final class SandboxProfile {
  /// Creates the answer.
  const SandboxProfile({
    required this.name,
    required this.writable,
    required this.unreadable,
    this.hosts = const [],
    this.opensSharedTemp = false,
  });

  /// Its name in `config.yaml`.
  final String name;

  /// The folders a task can write. `<run>` stands for the run's own folder, `~` for the home folder.
  final List<String> writable;

  /// The outermost folders a task cannot read, written the same way.
  final List<String> unreadable;

  /// The hosts a task can reach without asking for them.
  final List<String> hosts;

  /// Whether it opens the temporary folder that the user's apps share.
  final bool opensSharedTemp;
}

/// Whether tasks can run in a sandbox on the daemon's machine, and what a sandbox allows there.
final class SandboxStatus {
  /// Creates the answer.
  const SandboxStatus({
    required this.engine,
    required this.engineInstallCommand,
    required this.profiles,
    required this.users,
    required this.ownUserAllowed,
    this.gvisorInstalled,
    this.refusedAccounts = const [],
  });

  /// What the sandbox is built with.
  final List<EngineCheck> engine;

  /// The command that installs all of [engine].
  final String engineInstallCommand;

  /// The profiles a task can choose from.
  final List<SandboxProfile> profiles;

  /// The macOS users for strict tasks; null on other systems.
  final SandboxUsers? users;

  /// Whether an administrator allowed sandboxed tasks to run as the user themselves.
  final bool ownUserAllowed;

  /// Whether gVisor's `runsc` is there; null when that was not checked.
  final bool? gvisorInstalled;

  /// The accounts that get no runner, because `strict` cannot serve them.
  final List<String> refusedAccounts;
}
