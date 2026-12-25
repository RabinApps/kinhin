import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_channel.dart';
import '../rpc/rpc_failure.dart';

/// Calls with a typed answer.
extension AskChannel on RpcChannel {
  /// Calls [method] and reads the answer with [read]. An answer that cannot be read is an [RpcFailure] like any other.
  Future<T> ask<T>(RpcMethod method, T Function(Object? json) read, {Object? payload, Duration? deadline}) async {
    try {
      return read(
        deadline == null
            ? await call(method, payload: payload)
            : await call(method, payload: payload, deadline: deadline),
      );
    } on FormatException catch (error) {
      throw UnreadableAnswer('${method.raw}: ${error.message}');
    }
  }
}
