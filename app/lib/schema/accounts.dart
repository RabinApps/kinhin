import 'package:kinhin_schema/kinhin_schema.dart';

/// Whether the daemon holds the token of an account. It never says the token itself.
enum CredentialState {
  /// There is one.
  present,

  /// There is none.
  missing,

  /// The credential store does not let the daemon look; [Credential.problem] says why.
  locked,
}

/// What the daemon says about the token of one account.
final class Credential {
  /// Creates the answer for the account [name] on [forge].
  const Credential({required this.forge, required this.name, required this.state, this.problem});

  /// The account's forge.
  final ForgeId forge;

  /// The account's name in `config.yaml`.
  final String name;

  /// Whether there is a token.
  final CredentialState state;

  /// Why the credential store is locked, in the daemon's words.
  final String? problem;
}

/// What a token is asked to do: serve [scope] on [forge], for the account called [name].
final class AccountTarget {
  /// Creates the target.
  const AccountTarget({required this.forge, required this.name, this.scope = '', this.instance});

  /// The forge.
  final ForgeId forge;

  /// The account's name. Its stored token is used when a probe brings none.
  final String name;

  /// A repository, project, group, organisation or pool; empty when none is chosen yet.
  final String scope;

  /// The forge's address; null for the forge's own service.
  final String? instance;
}

/// What a forge said to a token.
final class ForgeProbe {
  /// Creates the answer.
  const ForgeProbe({this.problem, this.repositories = const [], this.visible = 0, this.check});

  /// Why the token does not work at all, in the forge's words; null when it does.
  final String? problem;

  /// The repositories it sees, for the picker: at most 300.
  final List<String> repositories;

  /// How many it sees.
  final int visible;

  /// Whether it can manage runners for the scope. Null without a scope, and for a forge that cannot be asked.
  final TokenCheck? check;
}

/// Whether a token can do its work for a scope.
final class TokenCheck {
  /// Creates the verdict.
  const TokenCheck({required this.ok, required this.message});

  /// Whether it can.
  final bool ok;

  /// The verdict in the daemon's words.
  final String message;
}

/// How far a tool that runs jobs is on the daemon's machine.
enum ToolState {
  /// Not installed.
  missing,

  /// Installed, but its background service does not run.
  stopped,

  /// Ready to use.
  installed,

  /// It cannot run on this machine; [SetupTool.problem] says why.
  unsupported,
}

/// A tool that runs jobs.
final class SetupTool {
  /// Creates the tool behind [runtime].
  const SetupTool({required this.runtime, required this.state, this.problem, this.options = const []});

  /// The runtime it makes possible.
  final RuntimeId runtime;

  /// How far it is.
  final ToolState state;

  /// Why it is missing or cannot run, in the daemon's words.
  final String? problem;

  /// The ways to install it on this machine, the best one first.
  final List<InstallOption> options;
}

/// One way to install a tool.
final class InstallOption {
  /// Creates the option.
  const InstallOption({
    required this.method,
    required this.title,
    required this.detail,
    this.command,
    this.download,
    this.needsHomebrew = false,
  });

  /// Names it in the request to install.
  final String method;

  /// Its name.
  final String title;

  /// What to expect: size, prompts, and what is left to do.
  final String detail;

  /// What the daemon will run; null when only the user can install it.
  final String? command;

  /// Where to get it by hand.
  final Uri? download;

  /// Whether [command] runs Homebrew.
  final bool needsHomebrew;
}

/// How far the image for macOS jobs is.
enum SetupImageState {
  /// Not there.
  missing,

  /// The daemon builds it now.
  building,

  /// Ready.
  ready,
}

/// What the machine has to run jobs on. The setup wizard shows it.
final class SetupStatus {
  /// Creates the answer.
  const SetupStatus({required this.tools, required this.image, required this.imageState, this.hasHomebrew = true});

  /// The tools for the machine's runtimes.
  final List<SetupTool> tools;

  /// The name of tart's base image.
  final String image;

  /// How far that image is.
  final SetupImageState imageState;

  /// Whether Homebrew is there to install tools with.
  final bool hasHomebrew;
}
