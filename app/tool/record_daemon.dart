// Records what a daemon answers, as a fixture for test/client/rust_daemon_test.dart.
//
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json>      from app/
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --edits
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --healing
//   dart run tool/record_daemon.dart <daemon.sock> <fixture.json> --tokens
//
// It asks only for what changes nothing; with `--edits` it records what the daemon answers to changes of its config.yaml,
// so give it one in a folder of its own. With `--healing` it approves the first fix that waits, so the fleet has to have
// one: the test "a fix that waits" of tool/real_daemon_test.dart says how to get it. With `--tokens` it stores and
// removes an invented token, so give it a daemon with an empty folder and without KINHIN_TOKEN_STORE. The name, the chip
// and the folders of the machine are replaced, and so is the time. See "Test against a real daemon" in
// docs/plans/rust-flutter/flutter-architecture.md.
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
  RpcMethod.etaStatus,
  RpcMethod.setupStatus,
  RpcMethod.runtimesStatus,
  RpcMethod.credentialStatus,
];

Future<void> main(List<String> arguments) async {
  final [socket, fixture, ...flags] = arguments;
  final answers = flags.contains('--edits')
      ? await _edits(socket)
      : flags.contains('--healing')
      ? await _healing(socket)
      : flags.contains('--tokens')
      ? await _tokens(socket)
      : {for (final method in _methods) method.raw: await _ask(socket, method), ...await _pipeline(socket)};
  if (answers['host_info'] case {'payload': final Map<String, Object?> host}) {
    host['name'] = 'runner-01';
    host['chip'] = 'Example CPU';
  }
  if (answers['status'] case {'payload': final Map<String, Object?> status}) status['updatedAt'] = 788000000.5;
  final text = const JsonEncoder.withIndent('  ').convert(answers);
  await File(fixture).writeAsString('${text.replaceAll(File(socket).parent.path, '/home/me/.local/share/kinhin')}\n');
}

/// The pipeline of the first instance with a job, if there is one.
Future<Map<String, Object?>> _pipeline(String socket) async {
  final status = FleetStatus.fromJson((await _ask(socket, RpcMethod.status))['payload']);
  final busy = status.records.where((record) => record.phase == VmPhase.busy).firstOrNull;
  if (busy == null) return const {};
  return {
    RpcMethod.pipelineDetail.raw: await _ask(socket, RpcMethod.pipelineDetail, payload: {'id': busy.id}),
  };
}

/// The answers to `config_edit`, by what came of the change.
Future<Map<String, Object?>> _edits(String socket) async {
  Future<Map<String, Object?>> edit(Map<String, Object?> change, {String? revision}) async {
    final now = ConfigReply.fromJson((await _ask(socket, RpcMethod.configGet))['payload']);
    return _ask(socket, RpcMethod.configEdit, payload: {'revision': revision ?? now.revision, ...change});
  }

  Map<String, Object?> set(String key, Map<String, Object?> value) => {
    'edits': [
      {
        'action': 'set',
        'values': [
          {'key': key, ...value},
        ],
      },
    ],
  };
  final four = set('max_runners', {'number': 4});
  return {
    'saved': await edit(four),
    'unchanged': await edit(four),
    'conflict': await edit(four, revision: 'an older one'),
    'not_reloaded': await edit(set('warm_pool', {'number': 1})),
    'refused': await edit(set('image', {'text': '[REDACTED]'})),
    'text_refused': await edit({'text': 'accounts: ['}),
  };
}

/// The answers about the first event, before and after its fix is approved.
Future<Map<String, Object?>> _healing(String socket) async {
  final waiting = await _ask(socket, RpcMethod.healingStatus);
  final id = HealingSnapshot.fromJson(waiting['payload']).events.first.id;
  final approved = await _ask(socket, RpcMethod.healingApprove, payload: {'id': id});
  final running = await _ask(socket, RpcMethod.healingStatus);
  await Future<void>.delayed(const Duration(seconds: 5));
  return {
    'waiting': waiting,
    'approved': approved,
    'running': running,
    'done': await _ask(socket, RpcMethod.healingStatus),
    'closed': await _ask(socket, RpcMethod.healingDismiss, payload: {'id': id}),
    'unknown': await _ask(socket, RpcMethod.healingDismiss, payload: {'id': 'none'}),
  };
}

/// The answers about a token of a daemon without a config. None of them has the token.
Future<Map<String, Object?>> _tokens(String socket) async {
  const token = {'forge': 'gitea', 'name': 'gitea', 'token': 'invented'};
  const account = {'forge': 'gitea', 'name': 'gitea'};
  return {
    'not_answering': await _ask(socket, RpcMethod.forgeProbe, payload: {...token, 'instance': 'http://127.0.0.1:9'}),
    'wrong_address': await _ask(socket, RpcMethod.forgeProbe, payload: {...token, 'instance': 'http://192.0.2.1:3000'}),
    'missing': await _ask(socket, RpcMethod.credentialStatus),
    'set': await _ask(socket, RpcMethod.credentialSet, payload: token),
    'present': await _ask(socket, RpcMethod.credentialStatus),
    'deleted': await _ask(socket, RpcMethod.credentialDelete, payload: account),
  };
}

/// The answer to [method] in the daemon's own words: `payload`, or `error`.
Future<Map<String, Object?>> _ask(String path, RpcMethod method, {Object? payload}) async {
  final socket = await Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0);
  socket.writeln(
    jsonEncode(RpcRequest(id: 1, method: method, payload: payload == null ? null : Base64Json.encode(payload))),
  );
  final line = await utf8.decoder.bind(socket).transform(const LineSplitter()).first;
  socket.destroy();
  final response = RpcResponse.fromJson(jsonDecode(line));
  return {'payload': ?response.payload?.decode(), 'error': ?response.error};
}
