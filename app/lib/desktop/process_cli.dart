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

/// Runs the CLI as a program of its own, without a shell.
final class ProcessCli implements BundledCli {
  /// Creates the CLI at [path]. What `mount` prints tells whether the app [goesAway]; without [_mounts] it never does.
  ProcessCli(this.path, {this._mounts, this._grace = const Duration(seconds: 15)});

  /// The most output that is kept of each stream, in characters. The end is what counts.
  static const _keptOutput = 256 * 1024;

  @override
  final String? path;

  final Future<String> Function()? _mounts;

  /// How long it may take to put back what it held, before it is killed.
  final Duration _grace;

  // The app does not move while it runs.
  late final Future<bool> _goesAway = _look();

  Future<bool> _look() async {
    final (path, mounts) = (this.path, _mounts);
    return path != null && mounts != null && isOnReadOnlyVolume(path, await mounts());
  }

  @override
  Future<bool> goesAway() => _goesAway;

  @override
  CliRun run(List<String> arguments, {required Duration timeLimit}) {
    final stop = Completer<CliFailure>();
    void end(CliFailure why) {
      if (!stop.isCompleted) stop.complete(why);
    }

    return CliRun(
      _run(arguments, stop.future, Timer(timeLimit, () => end(const CliTimedOut()))),
      stop: () => end(const CliCancelled()),
    );
  }

  Future<CliResult> _run(List<String> arguments, Future<CliFailure> stop, Timer limit) async {
    CliFailure? stopped;
    Timer? kill;
    var hasEnded = false;
    try {
      final process = await Process.start(path!, arguments);
      unawaited(
        stop.then((why) {
          if (hasEnded) return;
          stopped = why;
          process.kill();
          kill = Timer(_grace, () => process.kill(ProcessSignal.sigkill));
        }),
      );
      // It may be gone before this arrives.
      process.stdin.done.ignore();
      process.stdin.close().ignore();
      final (output, errors) = (_Tail(process.stdout), _Tail(process.stderr));
      final code = await process.exitCode;
      // A program that it started may hold these open for longer.
      await Future.wait([output.done, errors.done]).timeout(const Duration(seconds: 2), onTimeout: () => const []);
      // What was finished in time counts, also when somebody asked it to stop.
      if (stopped case final why? when code != 0) throw why;
      return CliResult(exitCode: code, output: output.text, errors: errors.text);
    } on ProcessException catch (error) {
      throw CliNotStarted(error.message);
    } finally {
      hasEnded = true;
      limit.cancel();
      kill?.cancel();
    }
  }
}

/// The end of a stream of text.
final class _Tail {
  _Tail(Stream<List<int>> stream) {
    done = stream.transform(const Utf8Decoder(allowMalformed: true)).forEach((part) {
      text += part;
      if (text.length > ProcessCli._keptOutput) text = text.substring(text.length - ProcessCli._keptOutput);
    });
  }

  late final Future<void> done;
  String text = '';
}
