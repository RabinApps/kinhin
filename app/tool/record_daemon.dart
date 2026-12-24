// Records what a daemon answers, as a fixture for test/client/rust_daemon_test.dart.
//
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json>      from app/
//
// It asks only for what changes nothing. The name, the chip and the folders of the machine are replaced, and so is the
// time. See "Test against a real daemon" in docs/plans/rust-flutter/flutter-architecture.md.
import 'dart:convert';
import 'dart:io';

import 'package:kinhin_schema/kinhin_schema.dart';

const _methods = [
  RpcMethod.ping,
  RpcMethod.status,
  RpcMethod.hostInfo,
  RpcMethod.configGet,
  RpcMethod.configValidate,
  RpcMethod.doctor,
  RpcMethod.telemetryStatus,
  RpcMethod.healingStatus,
  RpcMethod.benchStatus,
];

Future<void> main(List<String> arguments) async {
  final [socket, fixture] = arguments;
  final answers = {for (final method in _methods) method.raw: await _ask(socket, method)};
  if (answers['host_info'] case {'payload': final Map<String, Object?> host}) {
    host['name'] = 'runner-01';
    host['chip'] = 'Example CPU';
  }
  if (answers['status'] case {'payload': final Map<String, Object?> status}) status['updatedAt'] = 788000000.5;
  final text = const JsonEncoder.withIndent('  ').convert(answers);
  await File(fixture).writeAsString('${text.replaceAll(File(socket).parent.path, '/home/me/.local/share/kinhin')}\n');
}

/// The answer to [method] in the daemon's own words: `payload`, or `error`.
Future<Map<String, Object?>> _ask(String path, RpcMethod method) async {
  final socket = await Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0);
  socket.writeln(jsonEncode(RpcRequest(id: 1, method: method)));
  final line = await utf8.decoder.bind(socket).transform(const LineSplitter()).first;
  socket.destroy();
  final response = RpcResponse.fromJson(jsonDecode(line));
  return {'payload': ?response.payload?.decode(), 'error': ?response.error};
}
