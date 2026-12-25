import 'dart:convert';
import 'dart:io';

import 'package:kinhin_app/rpc/rpc_channel.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// The recordings of `tool/record_daemon.dart`: a daemon with a good config, one without any, one with a job at
/// work (`live`), one that `strict` leaves without a runner, one with a route to the machine itself, and so on.
const recordings = [
  'ready',
  'webhook',
  'no_config',
  'no_accounts',
  'broken_config',
  'no_token',
  'unsupported',
  'not_in_use',
  'live',
  'strict',
  'strict_accounts',
  'sandbox_ready',
  'host_route',
];

/// A daemon that gives the answers that a real one gave. It does not know the methods without a recording.
final class RecordedDaemon implements RpcChannel {
  /// Reads the recording [name].
  RecordedDaemon(String name)
    : answers = jsonDecode(File('test/fixtures/rust_daemon/$name.json').readAsStringSync()) as Map<String, Object?>;

  /// A daemon with only [answers], by method.
  RecordedDaemon.of(this.answers);

  /// The daemon of `ready`, which had no tasks and no telemetry yet, with the answers of one that has.
  factory RecordedDaemon.withTasks() => RecordedDaemon('ready')..answers.addAll(RecordedDaemon('tasks').answers);

  /// What it says to each method: a `payload` or an `error`.
  final Map<String, Object?> answers;

  /// Every call, with its payload.
  final List<(String, Object?)> calls = [];

  /// How long the last caller would have waited.
  Duration? lastDeadline;

  /// The payload that answers [method].
  Map<String, Object?> payload(String method) =>
      (answers[method]! as Map<String, Object?>)['payload']! as Map<String, Object?>;

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = Duration.zero}) async {
    calls.add((method.raw, payload));
    lastDeadline = deadline;
    return switch (answers[method.raw]) {
      {'error': final String error} => throw RpcFailure.refused(error),
      // An action answers without a payload.
      Map(isEmpty: true) => null,
      {'payload': final Object payload} => payload,
      _ => throw RpcFailure.refused('undecodable request'),
    };
  }
}
