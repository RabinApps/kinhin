import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'bundled_cli.dart';

/// Where the CLI is for the app at [executable] on [system], the name from [Platform.operatingSystem]; null when the
/// bundle has none. Never one from the PATH: that is another copy, and maybe another version.
///
/// A debug build takes the path in `KINHIN_APP_CLI` instead ([allowOverride]). A release build ignores it, because who
/// can set a variable must not choose what is installed as a service.
String? bundledCliPath({
  required String system,
  required String executable,
  required Map<String, String> environment,
  required bool allowOverride,
}) {
  final chosen = environment['KINHIN_APP_CLI'] ?? '';
  if (allowOverride && chosen.isNotEmpty) return chosen;
  final folder = p.dirname(executable);
  // An AppImage is only mounted while it runs, so a service cannot run anything in it.
  final image = environment['APPDIR'] ?? '';
  if (system == 'linux' && image.isNotEmpty && p.isWithin(image, executable)) return null;
  final path = switch (system) {
    'macos' => p.join(p.dirname(folder), 'Resources', 'bin', 'kinhin'),
    'windows' => p.join(folder, 'kinhin.exe'),
    _ => p.join(folder, 'kinhin'),
  };
  // An app of that name would start itself, again and again.
  return p.equals(path, executable) || !File(path).existsSync() ? null : path;
}

/// Whether [path] is on a volume that [mounts], the output of `mount` on macOS, calls read-only: a disk image, or an app
/// that macOS runs from where it was downloaded. The system's own volume is always read-only and holds the folders of the
/// others, so it says nothing.
bool isOnReadOnlyVolume(String path, String mounts) {
  final lines = RegExp(r'^.+? on (/.+) \(([^()]*)\)$', multiLine: true).allMatches(mounts);
  String? options;
  var longest = 1;
  for (final line in lines) {
    final folder = line[1]!;
    if (folder.length <= longest || !p.posix.isWithin(folder, path)) continue;
    longest = folder.length;
    options = line[2];
  }
  return options?.split(', ').contains('read-only') ?? false;
}

/// The command that ends the program [pid] and everything that it started, on Windows. Without it a `docker` that the CLI
/// had started would go on, because ending a program there says nothing to the others.
List<String> taskkill(int pid) => [
  // By its full path, because Windows looks for a name in the current folder too.
  p.windows.join(Platform.environment['SystemRoot'] ?? r'C:\Windows', 'System32', 'taskkill.exe'),
  ...['/T', '/F', '/PID', '$pid'],
];

/// Runs the CLI as a program of its own, without a shell.
final class ProcessCli implements BundledCli {
  /// Creates the CLI at [path]. What `mount` prints tells whether the app [goesAway]; without [_mounts] it never does.
  ///
  /// It is stopped with SIGTERM, which it passes on to what it started. Windows has no such request, so there [taskkill]
  /// ends all of them at once, and the CLI puts nothing back. [stopWith] is another command for that.
  ProcessCli(
    this.path, {
    this._mounts,
    this._grace = const Duration(seconds: 15),
    List<String> Function(int pid)? stopWith,
  }) : _stopWith = stopWith ?? (Platform.isWindows ? taskkill : null);

  /// The most output that is kept of each stream, in characters. The end is what counts.
  static const _keptOutput = 256 * 1024;

  @override
  final String? path;

  final Future<String> Function()? _mounts;

  /// How long it may take to put back what it held, before it is killed.
  final Duration _grace;

  final List<String> Function(int pid)? _stopWith;

  // The app does not move while it runs.
  late final Future<bool> _goesAway = _look();

  Future<bool> _look() async {
    final (path, mounts) = (this.path, _mounts);
    return path != null && mounts != null && isOnReadOnlyVolume(path, await mounts());
  }

  @override
  Future<bool> goesAway() => _goesAway;

  @override
  CliRun run(List<String> arguments, {required Duration timeLimit, void Function(String line)? onLine}) {
    final stop = Completer<CliFailure>();
    void end(CliFailure why) {
      if (!stop.isCompleted) stop.complete(why);
    }

    return CliRun(
      _run(arguments, stop.future, Timer(timeLimit, () => end(const CliTimedOut())), onLine),
      stop: () => end(const CliCancelled()),
    );
  }

  Future<CliResult> _run(
    List<String> arguments,
    Future<CliFailure> stop,
    Timer limit,
    void Function(String line)? onLine,
  ) async {
    CliFailure? stopped;
    Timer? kill;
    var hasEnded = false;
    try {
      final process = await Process.start(path!, arguments);
      unawaited(
        stop.then((why) {
          if (hasEnded) return;
          stopped = why;
          kill = Timer(_grace, () => process.kill(ProcessSignal.sigkill));
          _stop(process).ignore();
        }),
      );
      // It may be gone before this arrives.
      process.stdin.done.ignore();
      process.stdin.close().ignore();
      final (output, errors) = (_Tail(process.stdout, onLine: onLine), _Tail(process.stderr));
      final code = await process.exitCode;
      // From here on its number may be that of another program.
      hasEnded = true;
      // A program that it started may hold these open for longer.
      await Future.wait([output.done, errors.done]).timeout(const Duration(seconds: 2), onTimeout: () => const []);
      // What was finished in time counts, also when somebody asked it to stop.
      if (stopped case final why? when code != 0) throw why;
      return CliResult(exitCode: code, output: output.text, errors: errors.text);
    } on ProcessException catch (error) {
      throw CliNotStarted(error.message);
    } finally {
      limit.cancel();
      kill?.cancel();
    }
  }

  Future<void> _stop(Process process) async {
    if (_stopWith case final command?) {
      final [program, ...arguments] = command(process.pid);
      try {
        await Process.run(program, arguments);
      } on ProcessException {
        // Then at least the CLI itself ends.
      }
    }
    process.kill();
  }
}

/// The end of a stream of text.
final class _Tail {
  _Tail(Stream<List<int>> stream, {void Function(String line)? onLine}) {
    // It also understands the line ends of Windows, and a line that comes in pieces.
    final lines = onLine == null ? null : const LineSplitter().startChunkedConversion(_Lines(onLine));
    done = stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach((part) {
          lines?.add(part);
          text += part;
          if (text.length > ProcessCli._keptOutput) text = text.substring(text.length - ProcessCli._keptOutput);
        })
        .whenComplete(() => lines?.close());
  }

  late final Future<void> done;
  String text = '';
}

/// Hands on each line.
final class _Lines implements Sink<String> {
  const _Lines(this._onLine);

  final void Function(String line) _onLine;

  @override
  void add(String line) => _onLine(line);

  @override
  void close() {}
}
