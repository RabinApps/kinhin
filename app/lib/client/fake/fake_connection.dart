import '../../rpc/rpc_failure.dart';

/// Whether the calls of a fake get through. All areas of one `FakeKinhinClient` share it.
final class FakeConnection {
  /// While set, every call fails with it.
  RpcFailure? failure;

  /// The next call fails with it, and the calls after that work again.
  RpcFailure? failOnce;

  /// Every call starts here.
  void check() {
    final once = failOnce;
    failOnce = null;
    if (failure ?? once case final failure?) throw failure;
  }
}
