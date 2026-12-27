import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kinhin_schema/kinhin_schema.dart';

import 'rpc_channel.dart';
import 'rpc_failure.dart';
import 'rpc_message.dart';
import 'socket_channel.dart';

/// Calls the daemon on Windows, where it has a named pipe that Dart cannot open. The CLI in the app's bundle carries the
/// calls: it runs as long as the app and checks whose daemon it is (`docs/rpc-protocol.md`, "The relay of the app").
final class RelayChannel implements RpcChannel {
  /// Creates a channel through the CLI at [cli] to the daemon whose socket would be at [path]. Without a CLI every call
  /// fails with [CliMissing]. Nothing starts until the first call.
  RelayChannel(this.cli, this.path);

  /// The argument that makes the CLI a relay: `RELAY_ARGUMENT` in `crates/kinhin-daemon/src/relay.rs`.
  static const argument = '__app-relay';

  /// The CLI in the app's bundle.
  final String? cli;

  /// Stands for the daemon. The name of its pipe follows from it.
  final String path;

  int _lastId = 0;

  // One for all calls. A new one takes its place when it ends.
  Future<_Relay>? _relay;

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = SocketChannel.defaultDeadline}) async {
    final cli = this.cli;
    if (cli == null) throw const CliMissing();
    final id = ++_lastId;
    final request = requestLine(id, method, payload);
    final relay = await (_relay ??= _start(cli));
    final answer = await relay.ask(id, request, deadline);
    final (kind, rest) = switch (answer.indexOf(' ')) {
      -1 => (answer, ''),
      final end => (answer.substring(0, end), answer.substring(end + 1)),
    };
    return switch (kind) {
      'answer' => readAnswer(rest, id),
      'absent' => throw const DaemonNotRunning(),
      'late' => throw DaemonTimedOut(deadline),
      'failed' => throw UnreadableAnswer(rest),
      _ => throw const UnreadableAnswer('kinhin did not carry the call'),
    };
  }

  Future<_Relay> _start(String cli) async {
    try {
      final process = await Process.start(cli, [argument, path]);
      return _Relay(process, onEnd: () => _relay = null);
    } on ProcessException catch (error) {
      _relay = null;
      throw UnreadableAnswer('kinhin could not be started: ${error.message}');
    }
  }
}

/// A CLI that runs as a relay. It ends when the app does, because that closes its input.
final class _Relay {
  _Relay(this._process, {required void Function() onEnd}) {
    // A write that fails also ends the output below, which reports it.
    _process.stdin.done.ignore();
    _process.stderr.drain<void>().ignore();
    _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          _take,
          onDone: () {
            onEnd();
            for (final call in _calls.values) {
              call.complete('failed the connection broke');
            }
            _calls.clear();
          },
        );
  }

  final Process _process;
  final _calls = <int, Completer<String>>{};

  void _take(String line) {
    final [number, ...rest] = line.split(' ');
    // Nobody waits any more for a call that took too long.
    _calls.remove(int.tryParse(number))?.complete(rest.join(' '));
  }

  /// Hands over [request] and returns what became of it, in the relay's words.
  Future<String> ask(int id, String request, Duration deadline) {
    final call = _calls[id] = Completer<String>();
    _process.stdin.add(utf8.encode('$id ${deadline.inMilliseconds} $request\n'));
    // The relay ends the call at the deadline too. This is for one that hangs.
    return call.future.timeout(
      deadline,
      onTimeout: () {
        _calls.remove(id);
        return 'late';
      },
    );
  }
}
