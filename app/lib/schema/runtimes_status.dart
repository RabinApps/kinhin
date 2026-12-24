import 'package:kinhin_schema/kinhin_schema.dart';

/// How a runtime does on the daemon's machine.
enum RuntimeHealth {
  /// It can run jobs.
  ready,

  /// Its tool is not there.
  missing,

  /// Its tool is there and does not work; [RuntimeTool.problem] says why.
  broken,
}

/// The tools of the runtimes on the daemon's machine.
final class RuntimesStatus {
  /// Creates the answer.
  const RuntimesStatus({required this.homebrew, required this.tools});

  /// Whether Homebrew is installed, which most installs need.
  final bool homebrew;

  /// The tool of each runtime that needs one.
  final Map<RuntimeId, RuntimeTool> tools;
}

/// The tool behind one runtime: `tart`, `container` or `docker`.
final class RuntimeTool {
  /// Creates the answer.
  const RuntimeTool({
    required this.health,
    this.path,
    this.source,
    this.missingPath,
    this.blocked,
    this.problem,
    this.serviceRunning,
    this.labels = const [],
    this.builtImages,
    this.appPath,
    this.installOptions = const [],
  });

  /// How it does.
  final RuntimeHealth health;

  /// Where the tool is; null when it is not installed.
  final String? path;

  /// Who installed it, such as `Homebrew`; null when that cannot be told.
  final String? source;

  /// The path that `config.yaml` names for it, when nothing is there.
  final String? missingPath;

  /// Why this machine cannot run it at all, in the daemon's words.
  final String? blocked;

  /// What is wrong with it, in the daemon's words.
  final String? problem;

  /// Whether its service runs; null when it has none.
  final bool? serviceRunning;

  /// The labels its runners carry.
  final List<String> labels;

  /// The images built for it, by the names in `config.yaml`; null when they could not be listed.
  final Set<String>? builtImages;

  /// The app to open when its service is not running, such as Docker Desktop.
  final String? appPath;

  /// The ways to install it here, best first.
  final List<InstallOption> installOptions;

  /// Whether the tool is there.
  bool get installed => path != null;
}

/// One way to install a tool.
final class InstallOption {
  /// Creates the option.
  const InstallOption({
    required this.id,
    required this.title,
    required this.detail,
    this.command = '',
    this.manualUrl,
    this.needsHomebrew = true,
    this.needsTerminal = false,
  });

  /// Names it in the request to install.
  final String id;

  /// Its name.
  final String title;

  /// What to expect of it, in the daemon's words.
  final String detail;

  /// The commands, as the user could paste them into a terminal.
  final String command;

  /// Where to download it by hand.
  final Uri? manualUrl;

  /// Whether it is done with Homebrew.
  final bool needsHomebrew;

  /// Whether only the user can do it, in a terminal, because it needs `sudo`.
  final bool needsTerminal;
}

/// A base image pinned to the exact version its registry serves now.
final class PinnedImage {
  /// Creates the answer.
  const PinnedImage({required this.reference, required this.message});

  /// The reference with its digest.
  final String reference;

  /// What was done, in the daemon's words.
  final String message;
}
