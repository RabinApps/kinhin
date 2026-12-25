import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/rpc/socket_channel.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A real server on a real socket, which answers each request line with [respond].
Future<String> serve(FutureOr<void> Function(Socket client, Map<String, Object?> request) respond) async {
  // Under the system's temporary directory, because a socket's path has to be short.
  final directory = await Directory.systemTemp.createTemp('ka');
  final path = '${directory.path}${Platform.pathSeparator}s';
  final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
  final clients = <Socket>[];
  server.listen((client) {
    clients.add(client);
    client.done.ignore();
    client
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => respond(client, jsonDecode(line) as Map<String, Object?>), onError: (_) {});
  });
  addTearDown(() async {
    for (final client in clients) {
      client.destroy();
    }
    await server.close();
    await directory.delete(recursive: true);
  });
  return path;
}

void answer(Socket client, Object? id, {bool ok = true, String? error, Object? payload}) => client.write(
  '${jsonEncode({'id': id, 'ok': ok, 'error': ?error, 'payload': ?(payload == null ? null : base64Encode(utf8.encode(jsonEncode(payload))))})}\n',
);

SocketChannel channel(String path, {int maxAnswerBytes = 4096}) =>
    SocketChannel(path, retryDelay: const Duration(milliseconds: 10), maxAnswerBytes: maxAnswerBytes);

Matcher unreadable(String detail) =>
    throwsA(isA<UnreadableAnswer>().having((failure) => failure.detail, 'detail', contains(detail)));

void main() {
  test('sends the method and payload, and returns the decoded answer', () async {
    final requests = <Map<String, Object?>>[];
    final path = await serve((client, request) {
      requests.add(request);
      answer(client, request['id'], payload: {'pong': true});
    });
    final rpc = channel(path);
    expect(await rpc.call(RpcMethod.ping), {'pong': true});
    expect(await rpc.call(RpcMethod.deleteVm, payload: {'id': 'vm-a1'}), {'pong': true});
    expect(requests.first, {'id': 1, 'method': 'ping', 'withoutCommands': true});
    expect(requests.last['id'], 2);
    expect(jsonDecode(utf8.decode(base64Decode(requests.last['payload']! as String))), {'id': 'vm-a1'});
  });

  test('puts an answer together that arrives in pieces', () async {
    final path = await serve((client, request) async {
      client.write('{"id":${request['id']},');
      await client.flush();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      client.write('"ok":true}\nafter the line');
    });
    expect(await channel(path).call(RpcMethod.start), isNull);
  });

  test('passes on a refusal, also without a reason', () async {
    final path = await serve((client, request) => answer(client, -1, ok: false, error: 'busy'));
    await expectLater(
      channel(path).call(RpcMethod.start),
      throwsA(isA<DaemonRefused>().having((it) => it.message, 'message', 'busy')),
    );
    final silent = await serve((client, request) => answer(client, request['id'], ok: false));
    await expectLater(
      channel(silent).call(RpcMethod.start),
      throwsA(isA<DaemonRefused>().having((it) => it.message, 'message', 'no reason given')),
    );
  });

  test('a daemon without the method is too old, in the words of both daemons', () async {
    // The Rust daemon's sentence comes from its source, so that a change there is noticed here.
    final source = File('../crates/kinhin-daemon/src/service.rs').readAsStringSync();
    final sentence = RegExp(r'fn not_ported.*?"([^"]+)"', dotAll: true).firstMatch(source)![1]!;
    for (final reason in ['undecodable request', sentence.replaceFirst('{feature}', 'benchmarks')]) {
      final path = await serve((client, request) => answer(client, request['id'], ok: false, error: reason));
      await expectLater(channel(path).call(RpcMethod.start), throwsA(isA<DaemonTooOld>()), reason: reason);
    }
  });

  test('gives up at the deadline', () async {
    final path = await serve((client, request) {});
    await expectLater(
      channel(path).call(RpcMethod.stop, deadline: const Duration(milliseconds: 30)),
      throwsA(isA<DaemonTimedOut>()),
    );
  });

  test('says what is wrong with an answer it cannot use', () async {
    Future<void> expectUnreadable(String detail, void Function(Socket client, Object? id) respond) async {
      final path = await serve((client, request) => respond(client, request['id']));
      await expectLater(channel(path).call(RpcMethod.status), unreadable(detail));
    }

    await expectUnreadable('another request', (client, id) => answer(client, 99));
    await expectUnreadable('Unexpected', (client, id) => client.write('{nonsense\n'));
    await expectUnreadable('too large', (client, id) => client.write('x' * 5000));
    await expectUnreadable('closed before an answer', (client, id) => unawaited(client.close()));
  });

  test('a daemon that goes away in the middle is a failure like any other', () async {
    final path = await serve((client, request) => client.destroy());
    await expectLater(channel(path).call(RpcMethod.status, payload: 'x' * 500000), throwsA(isA<UnreadableAnswer>()));
  });

  test('says that nothing listens', () async {
    final directory = await Directory.systemTemp.createTemp('ka');
    addTearDown(() => directory.delete(recursive: true));
    await expectLater(channel('${directory.path}/none').call(RpcMethod.ping), throwsA(isA<DaemonNotRunning>()));
  });

  test('connects on the second try when the first is refused', () async {
    final directory = await Directory.systemTemp.createTemp('ka');
    final path = '${directory.path}/s';
    final waiting = SocketChannel(path, retryDelay: const Duration(milliseconds: 200)).call(RpcMethod.start);
    final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
    server.listen((client) => client.listen((_) => answer(client, 1)));
    addTearDown(() async {
      await server.close();
      await directory.delete(recursive: true);
    });
    expect(await waiting, isNull);
  });

  test('refuses a path that no Unix socket can have, counted in bytes', () {
    final path = '/${'ü' * 60}';
    expect(channel(path).call(RpcMethod.ping), throwsA(isA<SocketPathTooLong>()));
  });

  test('failures say what happened, for the log', () {
    expect('${const DaemonNotRunning()}', 'DaemonNotRunning');
    expect('${const SocketPathTooLong('/x')}', 'SocketPathTooLong: /x');
    expect('${const DaemonTimedOut(Duration(seconds: 60))}', 'DaemonTimedOut after 60s');
    expect('${const DaemonRefused('no')}', 'DaemonRefused: no');
    expect('${const UnreadableAnswer('bad')}', 'UnreadableAnswer: bad');
  });
}
