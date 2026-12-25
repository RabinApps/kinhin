import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

/// Makes the app run once for each folder of settings. Two copies would show two tray items, tell everything twice and
/// overwrite each other's settings, and a copy that starts hidden looks like an app that does not start.
///
/// The first copy holds a lock, which the system takes back when it ends, also after a crash. The next one asks the
/// first through a socket to open its window. The answer is the number of the first one's process.
///
/// A copy that another one started to take its place waits for the lock instead ([afterFlag]).
final class OnlyCopy {
  /// Creates it for the settings in [_folder].
  ///
  /// With [_after], the number of a process, it takes the place of that copy: it waits for the lock at most
  /// [_patience], and ends a copy that hangs with [_end].
  OnlyCopy(
    this._folder, {
    this._lock = _lockFile,
    this._after,
    this._patience = const Duration(seconds: 10),
    this._end = _kill,
  });

  /// The argument before the number of the process whose place the app takes.
  static const afterFlag = '--after';

  /// The process that the command line [arguments] name after [afterFlag]; null when they name none.
  static int? afterIn(List<String> arguments) {
    final at = arguments.indexOf(afterFlag);
    final number = at < 0 || at + 1 >= arguments.length ? null : int.tryParse(arguments[at + 1]);
    // 0 and less are groups of processes on Linux, and never one that the app was.
    return number != null && number > 0 && number != pid ? number : null;
  }

  final Directory _folder;
  final Future<RandomAccessFile?> Function(File file) _lock;
  final int? _after;
  final Duration _patience;
  final void Function(int process) _end;
  RandomAccessFile? _held;

  /// The locks of this process. Dart closes a file that nothing points at any more, and the lock would go with it.
  static final Set<RandomAccessFile> _locks = {};
  ServerSocket? _socket;

  /// Whether this is the only copy, or the first one does not answer: an app too many is better than none. Later
  /// copies call [onOpen]. When it answers no, the first copy's window is open and this one must end.
  Future<bool> claim({required void Function() onOpen}) async {
    final address = InternetAddress(path.join(_folder.path, 'app.sock'), type: InternetAddressType.unix);
    try {
      _folder.createSync(recursive: true);
      final lock = File(path.join(_folder.path, 'app.lock'));
      _held = await _lock(lock);
      final after = _after;
      if (_held == null && after != null) {
        await _waitFor(lock);
        if (_held == null) {
          // It hangs, unless the user opened a third copy meanwhile.
          final first = await _wake(address, tries: 1);
          if (first != null && first != after) return false;
          _end(after);
          await _waitFor(lock);
        }
      }
      if (_held == null) return await _wake(address) == null;
      _locks.add(_held!);
      // Left behind by a copy that crashed.
      final old = File(address.address);
      if (FileSystemEntity.typeSync(old.path) != FileSystemEntityType.notFound) old.deleteSync();
      _socket = await ServerSocket.bind(address, 0);
      _socket!.listen((caller) {
        // The other one may be gone already.
        caller.done.ignore();
        caller
          ..write('$pid')
          ..close().ignore();
        onOpen();
      });
    } on IOException {
      // A folder that cannot be written.
    }
    return true;
  }

  Future<void> _waitFor(File lock) async {
    final waited = Stopwatch()..start();
    while (_held == null && waited.elapsed < _patience) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      _held = await _lock(lock);
    }
  }

  /// Asks the first copy to open its window, and gives the number of its process: 0 when it does not say one, null when
  /// it does not answer. It may still be starting.
  static Future<int?> _wake(InternetAddress address, {int tries = 10}) async {
    for (var tried = 0; tried < tries; tried++) {
      try {
        final socket = await Socket.connect(address, 0, timeout: const Duration(seconds: 1));
        try {
          // The system takes the call also for a program that hangs, so only the answer counts.
          final answer = await utf8.decodeStream(socket).timeout(const Duration(seconds: 3));
          return int.tryParse(answer) ?? 0;
        } on TimeoutException {
          return null;
        } finally {
          socket.destroy();
        }
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    return null;
  }

  static void _kill(int process) => Process.killPid(process, ProcessSignal.sigkill);

  /// Lets another copy be the first.
  Future<void> release() async {
    await _socket?.close();
    _locks.remove(_held);
    await _held?.close();
  }
}

/// Null when another process holds the lock.
Future<RandomAccessFile?> _lockFile(File file) async {
  final open = await file.open(mode: FileMode.append);
  try {
    return await open.lock();
  } on FileSystemException {
    await open.close();
    return null;
  }
}
