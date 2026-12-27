import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/rpc/daemon_channel.dart';
import 'package:kinhin_app/rpc/relay_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/rpc/socket_channel.dart';
import 'package:kinhin_app/rpc/support_directory.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// A program in place of the CLI. The app gives it no more than the relay's arguments, so it is Dart behind a script. It
/// keeps its input in `seen`, and does what the method of a request says.
String _program(Directory folder) {
  final code = File('${folder.path}/relay.dart')
    ..writeAsStringSync(r'''
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final seen = File.fromUri(Platform.script.resolve('seen'));
  void note(String line) => seen.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
  note(arguments.join('|'));
  String? held;
  await for (final line in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    note(line);
    final [number, _, ...rest] = line.split(' ');
    final request = jsonDecode(rest.join(' ')) as Map<String, Object?>;
    final id = request['id'];
    switch (request['method']) {
      case 'ping':
        final payload = base64Encode(utf8.encode('{"pong":"dépêche"}'));
        stdout.writeln('$number answer {"id":$id,"ok":true,"payload":"$payload"}');
      // Answered after the next one.
      case 'pause':
        held = '$number answer {"id":$id,"ok":true}';
      case 'resume':
        stdout.writeln('$number answer {"id":$id,"ok":true}');
        stdout.writeln(held);
      case 'start':
        stdout.writeln('$number answer {"id":-1,"ok":false,"error":"no room here"}');
      case 'stop':
        stdout.writeln('$number absent');
      case 'status':
        stdout.writeln('$number late');
      case 'logs':
        stdout.writeln('$number failed it is not ours');
      case 'healing_status':
        stdout.writeln('$number what');
      case 'host_info':
        stdout.writeln('$number answer {nonsense');
      case 'reload_config':
        exit(1);
    }
  }
  note('end');
}
''');
  // `flutter test` runs in a program of its own, so the one of Dart is found beside Flutter's.
  final dart = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}';
  final script = File('${folder.path}/kinhin${Platform.isWindows ? '.bat' : ''}')
    ..writeAsStringSync(
      Platform.isWindows ? '@"$dart" "${code.path}" %*\r\n' : '#!/bin/sh\nexec "$dart" "${code.path}" "\$@"\n',
    );
  if (!Platform.isWindows) Process.runSync('chmod', ['+x', script.path]);
  return script.path;
}

void main() {
  late Directory folder;
  late RelayChannel channel;
  List<String> seen() => File('${folder.path}/seen').readAsLinesSync();

  setUp(() {
    folder = Directory.systemTemp.createTempSync('kinhin-relay');
    channel = RelayChannel(_program(folder), '/data/daemon.sock');
  });

  // Ends the program, which would hold its folder on Windows.
  tearDown(() async {
    await channel.call(RpcMethod.reloadConfig).onError<RpcFailure>((_, _) => null);
    folder.deleteSync(recursive: true);
  });

  test('one program carries every call, and answers in any order', () async {
    final paused = channel.call(RpcMethod.pause);
    await expectLater(channel.call(RpcMethod.resume), completion(isNull));
    expect(await paused, isNull);
    expect(await channel.call(RpcMethod.ping, deadline: const Duration(seconds: 30)), {'pong': 'dépêche'});
    expect(await channel.call(RpcMethod.ping, payload: {'a': 1}), {'pong': 'dépêche'});
    final [arguments, pause, _, ping, last] = seen();
    expect(arguments, '__app-relay|/data/daemon.sock');
    expect(pause, '1 60000 {"id":1,"method":"pause","withoutCommands":true}');
    expect(ping, startsWith('3 30000 {'));
    final request = jsonDecode(last.split(' ').last) as Map<String, Object?>;
    expect(utf8.decode(base64Decode(request['payload']! as String)), '{"a":1}');
  });

  test('says why there is no answer', () async {
    Future<void> expectFailure(RpcMethod method, String failure) =>
        expectLater(channel.call(method), throwsA(isA<RpcFailure>().having((it) => '$it', 'failure', failure)));
    await expectFailure(RpcMethod.start, 'DaemonRefused: no room here');
    await expectFailure(RpcMethod.stop, 'DaemonNotRunning');
    await expectFailure(RpcMethod.status, 'DaemonTimedOut after 60s');
    await expectFailure(RpcMethod.logs, 'UnreadableAnswer: it is not ours');
    await expectFailure(RpcMethod.healingStatus, 'UnreadableAnswer: kinhin did not carry the call');
    await expectLater(channel.call(RpcMethod.hostInfo), throwsA(isA<UnreadableAnswer>()));
  });

  test('gives up at the deadline when the program hangs, and ignores a late answer', () async {
    await channel.call(RpcMethod.ping);
    await expectLater(
      channel.call(RpcMethod.pause, deadline: const Duration(milliseconds: 30)),
      throwsA(isA<DaemonTimedOut>()),
    );
    expect(await channel.call(RpcMethod.resume), isNull);
    expect(await channel.call(RpcMethod.ping), isNotNull);
  });

  test('a program that ends fails the calls it had, and another takes its place', () async {
    final paused = expectLater(
      channel.call(RpcMethod.pause),
      throwsA(isA<UnreadableAnswer>().having((it) => it.detail, 'detail', 'the connection broke')),
    );
    await expectLater(channel.call(RpcMethod.reloadConfig), throwsA(isA<UnreadableAnswer>()));
    await paused;
    expect(await channel.call(RpcMethod.ping), isNotNull);
    expect(seen().where((line) => line.startsWith('__app-relay')), hasLength(2));
  });

  test('without a CLI there is no way, and each call tries one that does not start', () async {
    await expectLater(RelayChannel(null, '/x').call(RpcMethod.ping), throwsA(isA<CliMissing>()));
    final broken = RelayChannel('${folder.path}/none', '/x');
    for (var tries = 0; tries < 2; tries++) {
      await expectLater(
        broken.call(RpcMethod.ping),
        throwsA(isA<UnreadableAnswer>().having((it) => it.detail, 'detail', startsWith('kinhin could not be started'))),
      );
    }
  });

  test('the argument is the one of the CLI', () {
    expect(
      File('../crates/kinhin-daemon/src/relay.rs').readAsStringSync(),
      contains('RELAY_ARGUMENT: &str = "${RelayChannel.argument}";'),
    );
  });

  test('only Windows needs the CLI to reach the daemon', () {
    for (final os in HostOs.values) {
      final channel = daemonChannel(os: os, path: '/data/daemon.sock', cli: '/app/kinhin');
      expect(channel, os == HostOs.windows ? isA<RelayChannel>() : isA<SocketChannel>());
    }
  });
}
