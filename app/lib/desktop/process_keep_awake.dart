import 'dart:async';
import 'dart:io';

import 'keep_awake.dart';

/// Starts a program with its arguments, like [Process.start].
typedef StartProcess = Future<Process> Function(String program, List<String> arguments);

/// Keeps the machine awake for as long as a small program of the system runs. Each of the commands below ends by itself
/// when the app does, also after a crash. Where the program is missing it does nothing.
final class ProcessKeepAwake implements KeepAwake {
  /// Creates it with the command that keeps the machine awake for a reason.
  ProcessKeepAwake(this._command, {this._start = Process.start});

  final List<String> Function(String reason) _command;
  final StartProcess _start;
  _Hold? _hold;

  @override
  void hold(String reason) {
    if (_hold != null) return;
    final [program, ...arguments] = _command(reason);
    final hold = _hold = _Hold();
    unawaited(
      hold.start(
        () => _start(program, arguments),
        onKilled: () {
          if (_hold == hold) _hold = null;
        },
      ),
    );
  }

  @override
  void release() {
    _hold?.end();
    _hold = null;
  }
}

/// One program, which may still be starting when it is no longer wanted.
final class _Hold {
  Process? _process;
  bool _hasEnded = false;

  /// Calls [onKilled] when someone else ended the program. One that ended by itself was refused, and would be again.
  Future<void> start(Future<Process> Function() start, {required void Function() onKilled}) async {
    final Process process;
    try {
      process = await start();
    } on ProcessException {
      return;
    }
    // What nobody reads or waits for stays open.
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    process.stdin.done.ignore();
    _process = process;
    unawaited(
      process.exitCode.then((code) {
        // The number of a signal.
        if (code < 0) onKilled();
      }),
    );
    if (_hasEnded) _stop(process);
  }

  void end() {
    _hasEnded = true;
    if (_process case final process?) _stop(process);
  }

  void _stop(Process process) {
    process.kill();
    process.stdin.close().ignore();
  }
}

/// macOS: the assertion that the Swift app holds, `-i` for idle sleep only. `-w` ends it with the process [app].
List<String> caffeinate(int app) => ['/usr/bin/caffeinate', '-i', '-w', '$app'];

/// Linux with systemd: a lock on idling and on sleep. Desktops put the machine to sleep by asking systemd, which refuses
/// while there is a lock on `sleep`; `idle` is for systemd's own timer. `cat` ends when the app does, because the app
/// holds the other end of its input, and the lock ends with it.
List<String> systemdInhibit(String reason) => [
  'systemd-inhibit',
  '--what=idle:sleep',
  '--mode=block',
  '--who=kinhin',
  '--why=$reason',
  'cat',
];
