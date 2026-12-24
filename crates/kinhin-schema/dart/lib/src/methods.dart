import 'generated/rpc.dart';

/// How the daemon serves one RPC method. The rows are in [methods].
final class MethodSpec {
  /// Creates a row.
  const MethodSpec(this.method, {required this.gated, this.request, this.response});

  /// The method.
  final RpcMethod method;

  /// Whether the daemon runs it through its serial gate, one at a time.
  final bool gated;

  /// The request payload, or null when the method takes nothing.
  final PayloadSpec? request;

  /// The response payload, or null when the method answers nothing.
  final PayloadSpec? response;
}

/// One payload of a method.
final class PayloadSpec {
  /// Creates the description of a payload.
  const PayloadSpec(this.typeName, {required this.optional});

  /// The type's name in `docs/schema/rpc.schema.json`, such as `VMRecord`.
  final String typeName;

  /// Whether the payload may be left out.
  final bool optional;
}

/// The table row for [method], or null for a method this version does not know.
MethodSpec? methodSpec(RpcMethod method) {
  for (final spec in methods) {
    if (spec.method == method) return spec;
  }
  return null;
}
