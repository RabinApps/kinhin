import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

import 'rpc_failure.dart';

/// The request for [method] as a line of JSON, without its line break.
String requestLine(int id, RpcMethod method, Object? payload) => jsonEncode(
  RpcRequest(
    id: id,
    method: method,
    payload: payload == null ? null : Base64Json.encode(payload),
    // The app has buttons. Where only a command helps, it shows that itself. An older daemon ignores this.
    withoutCommands: true,
  ).toJson(),
);

/// The decoded payload in [line], the answer to the request [id]. Throws an [RpcFailure].
Object? readAnswer(String line, int id) {
  final (RpcResponse, Object?) answer;
  try {
    final response = RpcResponse.fromJson(jsonDecode(line));
    answer = (response, response.payload?.decode());
  } on FormatException catch (error) {
    throw UnreadableAnswer(error.message);
  }
  final (response, result) = answer;
  // Before the id: the refusal of a request the daemon could not read has the id -1.
  if (!response.ok) throw RpcFailure.refused(response.error ?? 'no reason given');
  if (response.id != id) throw const UnreadableAnswer('the answer belongs to another request');
  return result;
}
