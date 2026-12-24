import 'package:kinhin_schema/kinhin_schema.dart';

/// Whether tasks can run in a sandbox on the daemon's machine, and what a sandbox allows there: the daemon's answer to
/// `isolation_status`. A part that is null was not looked at, or does not exist there, and never counts as ready.
final class SandboxStatus {
  /// Creates the view of an answer.
  const SandboxStatus(this._reply, {required this.canAllowOwnUser});

  final IsolationStatusReply _reply;

  /// Whether the daemon can change [ownUserAllowed].
  final bool canAllowOwnUser;

  /// What the sandbox is built with.
  List<IsolationEngineCheck>? get engine => _reply.engine;

  /// The command that installs what is missing; null when no command helps.
  String? get engineInstallCommand => _reply.engineInstallCommand;

  /// The profiles a task can choose from.
  List<IsolationProfile>? get profiles => _reply.profiles;

  /// The macOS users for strict tasks. No other system has them.
  IsolationUsers? get users => _reply.users;

  /// Whether sandboxed tasks may run as the user themselves. Only a Mac asks an administrator for it.
  bool? get ownUserAllowed => _reply.ownUserAllowed;

  /// Whether gVisor's `runsc` is there.
  bool? get gvisorInstalled => _reply.gvisorInstalled;

  /// The names of the accounts that get no runner, because `strict` cannot serve them.
  Iterable<String> get refusedAccounts => _reply.refusedAccounts;

  /// Why the account called [name] gets no runner, in the daemon's words; null when it did not say.
  String? refusalOf(String name) =>
      _reply.accountRefusals?.where((refusal) => refusal.name == name).firstOrNull?.reason;
}
