import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/app_log.dart';
import 'package:kinhin_app/state/logs_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  final start = DateTime(2026, 5, 4);
  late FakeKinhinClient client;
  late AppLog log;
  late LogsController logs;
  late int second;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    second = 0;
    log = AppLog(now: () => start.add(Duration(seconds: second)));
    logs = LogsController(client.diagnostics, log: log);
  });
  tearDown(() => logs.dispose());

  LogEntry daemon(int seq, int at) => LogEntry(
    timestamp: ReferenceDate.fromDateTime(start.add(Duration(seconds: at))),
    level: 'info',
    component: 'fleet',
    message: 'daemon $at',
    seq: seq,
  );
  void app(int at) {
    second = at;
    log.info('app', 'app $at');
  }

  List<String> shown() => [for (final line in logs.visible) line.message];

  test('puts the lines of the app and the daemon in the order of time', () async {
    app(2);
    app(4);
    client.diagnostics.log = [daemon(7, 1), daemon(8, 3), daemon(9, 4)];
    await logs.refresh();
    expect(shown(), ['daemon 1', 'app 2', 'daemon 3', 'app 4', 'daemon 4']);
    app(5);
    client.diagnostics.log = [daemon(8, 3), daemon(9, 4), daemon(10, 6)];
    await logs.refresh();
    expect(shown().skip(5), ['app 5', 'daemon 6']);
    expect([for (final line in logs.value!) line.seq], [1, 2, 3, 4, 5, 6, 7]);
    // A daemon that started again.
    client.diagnostics.log = [daemon(1, 7)];
    await logs.refresh();
    expect(shown().last, 'daemon 7');
    expect(shown(), hasLength(8));
  });

  test('shows the lines of the app also when the daemon does not answer', () async {
    client.failure = const DaemonNotRunning();
    await logs.refresh();
    expect(logs.value, isNull);
    app(1);
    await logs.refresh();
    expect(shown(), ['app 1']);
    expect(logs.failure, isA<DaemonNotRunning>());
  });
}
