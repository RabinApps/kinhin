/// How much a reset erases.
enum ResetScope {
  /// `config.yaml`, every stored token, logs and local state.
  config,

  /// The background daemon.
  daemon,

  /// The sandbox users of a Mac.
  sandbox,

  /// All of kinhin, with its machines and images.
  all;

  /// Whether it erases the settings and the credentials, and so the app's preferences with them.
  bool get includesConfig => this == config || this == all;
}

/// What a reset would do. Making the plan changes nothing.
final class ResetPlan {
  /// Creates the plan.
  const ResetPlan({required this.removes, this.notes = const [], this.problems = const []});

  /// What goes, one line each, in the daemon's words.
  final List<String> removes;

  /// What stays, and what else to know.
  final List<String> notes;

  /// What the daemon could not look at, and so will not remove.
  final List<String> problems;
}

/// What the command `kinhin` in a terminal is.
enum CommandLineState {
  /// A link to the CLI of this app.
  installed,

  /// A link to the CLI of another copy of the app.
  otherCopy,

  /// Something that this app did not put there, such as a Homebrew formula.
  foreign,

  /// Nothing yet; it can be installed.
  notInstalled,

  /// Nothing, and no folder on the PATH can be written.
  noWritableFolder,

  /// The app runs from a disk image or a download, where a link to it would break.
  needsMove,

  /// This build of the app has no CLI.
  notBundled,
}

/// The command `kinhin` in a terminal.
final class CommandLineTool {
  /// Creates the answer.
  const CommandLineTool(this.state, {this.path = '', this.source, this.needsPath = false});

  /// What it is.
  final CommandLineState state;

  /// The link, or the folder it would go in.
  final String path;

  /// Who installed a [CommandLineState.foreign] one, when that is known.
  final String? source;

  /// Whether it is in a folder that a shell may not search.
  final bool needsPath;
}

/// Whether the sandbox users can be used.
enum SandboxUsersState {
  /// They can.
  ready,

  /// There are none.
  notInstalled,

  /// Something is wrong with them.
  needsAttention,
}

/// The users that sandboxed tasks run as on a Mac.
final class SandboxUsers {
  /// Creates the answer.
  const SandboxUsers(this.state, {required this.installed, this.problems = const [], this.fix});

  /// Whether they can be used.
  final SandboxUsersState state;

  /// Whether there is something to remove.
  final bool installed;

  /// What is wrong, one line each.
  final List<String> problems;

  /// The command that installs or repairs them, for a terminal.
  final String? fix;
}

/// How a daemon gets to the app's version.
enum MismatchFix {
  /// It is this app's CLI: a restart is enough.
  restart,

  /// It is another copy: it has to be installed from this app.
  reinstall,
}

/// The daemon and the app are different versions.
final class DaemonMismatch {
  /// Creates the answer.
  const DaemonMismatch({this.daemonVersion, required this.appVersion, this.fix});

  /// The daemon's version; null for one too old to say.
  final String? daemonVersion;

  /// The version of this app, as the CLI in it tells it.
  final String appVersion;

  /// What helps; null when the app cannot do it.
  final MismatchFix? fix;
}

/// Whether the app can install, restart and remove the daemon, with the CLI in its bundle.
enum AppCli {
  /// It can.
  ready,

  /// The app runs from a disk image or a download, so the daemon cannot be installed from it.
  needsMove,

  /// This build of the app has no CLI.
  missing,
}

/// kinhin on this machine, as the app sees it. It can be asked while no daemon runs.
final class Installation {
  /// Creates the answer.
  const Installation({
    this.cli = AppCli.ready,
    required this.daemonInstalled,
    this.daemonBinaryMissing = false,
    this.mismatch,
    required this.logsFolder,
    this.commandLine,
    this.sandboxUsers,
  });

  /// What the app can do about the daemon.
  final AppCli cli;

  /// Whether the system starts the daemon at login.
  final bool daemonInstalled;

  /// Whether the daemon is installed but its program is gone.
  final bool daemonBinaryMissing;

  /// Set when the daemon that runs is another version.
  final DaemonMismatch? mismatch;

  /// The folder of the logs.
  final String logsFolder;

  /// The command `kinhin`; null on a system where the app cannot link it.
  final CommandLineTool? commandLine;

  /// Null on a system that has no sandbox users.
  final SandboxUsers? sandboxUsers;
}
