import 'dart:async';

import '../../rpc/rpc_failure.dart';
import '../../schema/app_update.dart';
import '../update_client.dart';

/// Updates that a test makes happen.
final class FakeUpdateClient implements UpdateClient {
  /// Creates the client, which finds [found].
  FakeUpdateClient({this.found = const UpdateCheck(current: '0.9.2')});

  @override
  bool isThere = true;

  /// What a check finds.
  UpdateCheck found;

  /// While set, a check fails with it.
  RpcFailure? failure;

  /// While set, a check ends when it does.
  Completer<void>? holds;

  /// How often it was asked to check.
  int checks = 0;

  /// How often it was asked to stop.
  int cancels = 0;

  /// Tells how far the installation is.
  late void Function(UpdateProgress progress) progress;

  Completer<UpdateOutcome>? _installing;

  /// Whether an installation is under way.
  bool get isInstalling => _installing != null;

  @override
  Future<UpdateCheck> check() async {
    checks++;
    await holds?.future;
    if (failure case final failure?) throw failure;
    return found;
  }

  @override
  Future<UpdateOutcome> install({required void Function(UpdateProgress progress) onProgress}) {
    progress = onProgress;
    return (_installing = Completer()).future;
  }

  /// Ends the installation.
  void finish([UpdateOutcome outcome = const UpdateOutcome(installed: '0.9.3')]) {
    _installing!.complete(outcome);
    _installing = null;
  }

  /// Ends the installation, because of [failure].
  void fail(RpcFailure failure) {
    _installing!.completeError(failure);
    _installing = null;
  }

  @override
  void cancel() => cancels++;
}
