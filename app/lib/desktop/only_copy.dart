import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as path;

/// Makes the app run once for each folder of settings. Two copies would show two tray items, tell everything twice and
/// overwrite each other's settings, and a copy that starts hidden looks like an app that does not start.
///
/// The first copy holds a lock, which the system takes back when it ends, also after a crash. The next one asks the
/// first through a socket to open its window.
final class OnlyCopy {
  /// Creates it for the settings in [_folder].
  OnlyCopy(this._folder, {this._lock = _lockFile});

  final Directory _folder;
  final Future<RandomAccessFile?> Function(File file) _lock;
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
      _held = await _lock(File(path.join(_folder.path, 'app.lock')));
      if (_held == null) return !await _wake(address);
      _locks.add(_held!);
      // Left behind by a copy that crashed.
      final old = File(address.address);
      if (FileSystemEntity.typeSync(old.path) != FileSystemEntityType.notFound) old.deleteSync();
      _socket = await ServerSocket.bind(address, 0);
      _socket!.listen((caller) {
        caller.destroy();
        onOpen();
      });
    } on IOException {
      // A folder that cannot be written.
    }
    return true;
  }

  /// Asks the first copy to open its window. It may still be starting.
  static Future<bool> _wake(InternetAddress address) async {
    for (var tries = 0; tries < 10; tries++) {
      try {
        (await Socket.connect(address, 0, timeout: const Duration(seconds: 1))).destroy();
        return true;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    return false;
  }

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
