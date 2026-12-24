import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/process_keep_awake.dart';

/// The input of a [_FakeProcess]. Closing it fails, as it does once the program has ended.
final class _BrokenInput extends Fake implements IOSink {
  bool isClosed = false;

  @override
  Future<void> get done => Future.error(const SocketException('Broken pipe'));

  @override
  Future<void> close() {
    isClosed = true;
    return Future.error(const SocketException('Broken pipe'));
  }
}

final class _FakeProcess extends Fake implements Process {
  int kills = 0;

  // Its owner closes it; the test looks whether it did.
  @override
  // ignore: close_sinks
  final _BrokenInput stdin = _BrokenInput();

  @override
  Stream<List<int>> get stdout => const Stream.empty();

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  final Completer<int> _exit = Completer();

  @override
  Future<int> get exitCode => _exit.future;

  /// Ends it with [code], as the system or the program itself does.
  void end(int code) => _exit.complete(code);

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    kills++;
    return true;
  }
}

void main() {
  late List<String> commands;
  late List<Completer<Process>> starts;
  late ProcessKeepAwake keepAwake;
  setUp(() {
    commands = [];
    starts = [];
    keepAwake = ProcessKeepAwake(
      (reason) => ['tool', '--why', reason],
      start: (program, arguments) {
        commands.add([program, ...arguments].join(' '));
        starts.add(Completer());
        return starts.last.future;
      },
    );
  });

  test('runs one program for as long as it holds', () async {
    keepAwake
      ..hold('jobs')
      ..hold('more jobs');
    final process = _FakeProcess();
    starts.single.complete(process);
    await pumpEventQueue();
    keepAwake.hold('still jobs');
    expect(commands, ['tool --why jobs']);
    expect(process.kills, 0);
    keepAwake
      ..release()
      ..release();
    await pumpEventQueue();
    expect((process.kills, process.stdin.isClosed), (1, true));
    keepAwake.hold('jobs again');
    expect(commands.last, 'tool --why jobs again');
  });

  test('ends a program that was still starting when it let go', () async {
    keepAwake
      ..hold('a')
      ..release()
      ..hold('b')
      ..release()
      ..hold('c');
    final processes = [for (final _ in starts) _FakeProcess()];
    // They need not start in order.
    for (final index in [2, 0, 1]) {
      starts[index].complete(processes[index]);
    }
    await pumpEventQueue();
    expect(processes.map((process) => process.kills), [1, 1, 0]);
    keepAwake.release();
    expect(processes.map((process) => process.kills), [1, 1, 1]);
  });

  test('does nothing where the program is missing', () async {
    keepAwake.hold('a');
    starts.single.completeError(const ProcessException('tool', [], 'No such file or directory', 2));
    await pumpEventQueue();
    keepAwake
      ..release()
      ..hold('b');
    expect(commands, hasLength(2));
  });

  test('starts anew after someone killed the program, and not after it refused', () async {
    final process = _FakeProcess();
    keepAwake.hold('a');
    starts.single.complete(process);
    await pumpEventQueue();
    process.end(-15);
    await pumpEventQueue();
    keepAwake.hold('a');
    expect(commands, hasLength(2));
    final refused = _FakeProcess();
    starts.last.complete(refused);
    await pumpEventQueue();
    refused.end(1);
    await pumpEventQueue();
    keepAwake.hold('a');
    expect(commands, hasLength(2));
  });

  test('the end of an old program does not touch the new one', () async {
    final old = _FakeProcess();
    keepAwake.hold('a');
    starts.single.complete(old);
    await pumpEventQueue();
    keepAwake
      ..release()
      ..hold('b');
    old.end(-15);
    await pumpEventQueue();
    keepAwake.hold('b');
    expect(commands, hasLength(2));
  });

  test('starts real programs unless it is told otherwise', () async {
    final folder = Directory.systemTemp.createTempSync('kinhin-awake');
    addTearDown(() => folder.deleteSync(recursive: true));
    final made = Directory('${folder.path}/made');
    final keepAwake = ProcessKeepAwake(
      (_) => Platform.isWindows ? ['cmd', '/c', 'mkdir', made.path.replaceAll('/', r'\')] : ['mkdir', made.path],
    )..hold('a');
    for (var tries = 0; tries < 100 && !made.existsSync(); tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    keepAwake.release();
    expect(made.existsSync(), isTrue);
  });

  test('asks each system only for idle sleep, and until the app ends', () {
    expect(caffeinate(42), ['/usr/bin/caffeinate', '-i', '-w', '42']);
    expect(systemdInhibit("it's a job"), [
      'systemd-inhibit',
      '--what=idle:sleep',
      '--mode=block',
      '--who=kinhin',
      "--why=it's a job",
      'cat',
    ]);
  });
}
