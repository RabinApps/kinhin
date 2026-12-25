import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_failure.dart';

/// The line of an account: what it is, or how the last thing the user did with it ended.
sealed class AccountStatus {
  const AccountStatus();
}

/// It has no token.
final class NotConnected extends AccountStatus {
  /// Creates the status.
  const NotConnected();
}

/// It has a token.
final class TokenStored extends AccountStatus {
  /// Creates the status.
  const TokenStored();
}

/// The credential store does not say whether it has a token.
final class StoreLocked extends AccountStatus {
  /// Creates the status.
  const StoreLocked(this.problem);

  /// Why, in the daemon's words.
  final String problem;
}

/// The user pressed Connect without a server address, which this forge needs.
final class NeedsServer extends AccountStatus {
  /// Creates the status.
  const NeedsServer();
}

/// The user pressed Connect without a token.
final class NeedsToken extends AccountStatus {
  /// Creates the status.
  const NeedsToken();
}

/// The user pressed Connect without a scope, and this forge's tokens can only be checked with one.
final class NeedsScope extends AccountStatus {
  /// Creates the status.
  const NeedsScope();
}

/// The forge is being asked.
final class CheckingToken extends AccountStatus {
  /// Creates the status.
  const CheckingToken();
}

/// The forge gave nothing for the token: it does not accept it, or it did not answer at all.
final class TokenRefused extends AccountStatus {
  /// Creates the status.
  const TokenRefused(this.reason, {this.code});

  /// Why, in the forge's words.
  final String reason;

  /// Which part of the connection to repair; null for a daemon that does not say.
  final ForgeProbeCode? code;

  /// Whether another token could help.
  bool get blamesToken => switch (code) {
    ForgeProbeCode.unreachable ||
    ForgeProbeCode.serverError ||
    ForgeProbeCode.rateLimited ||
    ForgeProbeCode.insecureAddress => false,
    _ => true,
  };
}

/// The token works and is stored.
final class Connected extends AccountStatus {
  /// Creates the status.
  const Connected(this.visible);

  /// How many repositories it sees.
  final int visible;
}

/// The forge said whether the token can manage runners for the account's scope.
final class TokenChecked extends AccountStatus {
  /// Creates the status.
  const TokenChecked(this.check, {this.code});

  /// The verdict.
  final ForgeProbeCheck check;

  /// What to repair when it is a bad one; null for a daemon that does not say.
  final ForgeProbeCode? code;
}

/// The token is stored, and the fleet does not use it.
final class TokenNotInUse extends AccountStatus {
  /// Creates the status.
  const TokenNotInUse(this.reason);

  /// Why, in the daemon's words.
  final String reason;
}

/// The account is in `config.yaml` with a new scope or server.
final class NowServing extends AccountStatus {
  /// Creates the status.
  const NowServing(this.scope);

  /// What it serves.
  final String scope;
}

/// The token was not checked, or not stored.
final class TokenNotSaved extends AccountStatus {
  /// Creates the status.
  const TokenNotSaved(this.failure);

  /// Why.
  final RpcFailure failure;
}

/// The scope or the server was not saved.
final class NotSaved extends AccountStatus {
  /// Creates the status.
  const NotSaved(this.failure);

  /// Why.
  final RpcFailure failure;
}

/// The account, or its token, was not removed.
final class NotRemoved extends AccountStatus {
  /// Creates the status.
  const NotRemoved(this.failure);

  /// Why.
  final RpcFailure failure;
}

/// The line under "Add an account": how the last change to the list ended.
sealed class ListStatus {
  const ListStatus();
}

/// A new account is in the list.
final class AccountAdded extends ListStatus {
  /// Creates the status.
  const AccountAdded(this.name);

  /// Its name.
  final String name;
}

/// An account and its token are gone.
final class AccountRemoved extends ListStatus {
  /// Creates the status.
  const AccountRemoved(this.name);

  /// Its name.
  final String name;
}

/// The account is gone, but its token is still stored.
final class TokenLeft extends ListStatus {
  /// Creates the status.
  const TokenLeft(this.failure);

  /// Why.
  final RpcFailure failure;
}

/// The new account needs a server address.
final class AddNeedsServer extends ListStatus {
  /// Creates the status.
  const AddNeedsServer(this.forge);

  /// Its forge.
  final ForgeId forge;
}

/// There is an account with this name.
final class NameTaken extends ListStatus {
  /// Creates the status.
  const NameTaken(this.name);

  /// The name.
  final String name;
}

/// The new account was not saved.
final class NotAdded extends ListStatus {
  /// Creates the status.
  const NotAdded(this.failure);

  /// Why.
  final RpcFailure failure;
}
