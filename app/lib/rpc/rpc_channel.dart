import 'package:kinhin_schema/kinhin_schema.dart';

/// One way to reach the daemon.
abstract interface class RpcChannel {
  /// Calls [method] and returns the decoded payload of the answer, or null when it has none. Throws an `RpcFailure`.
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline});
}
