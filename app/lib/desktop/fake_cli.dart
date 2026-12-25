import 'dart:async';

import 'bundled_cli.dart';
import 'daemon_service.dart';

/// A CLI that runs nothing.
final class FakeCli implements BundledCli {
  /// Creates the CLI at [path].
  FakeCli({this.path = '/Applications/kinhin.app/Contents/Resources/bin/kinhin'});

  @override
  String? path;

  /// Whether the app runs from a disk image.
  bool isOnDiskImage = false;

  /// What it was run with, one line each.
  final List<String> runs = [];

  /// Answers a run, which is a line of [runs]. A [CliFailure] that it throws is why the run did not end.
  FutureOr<CliResult> Function(String run) answer = (_) => const CliResult();

  /// The time limits of the [runs].
  final List<Duration> timeLimits = [];

  /// Prints a line of the last run that somebody listens to.
  late void Function(String line) say;

  /// How many runs were asked to stop.
  int cancelled = 0;

  @override
  Future<bool> goesAway() async => isOnDiskImage;

  @override
  CliRun run(List<String> arguments, {required Duration timeLimit, void Function(String line)? onLine}) {
    final line = arguments.join(' ');
    runs.add(line);
    timeLimits.add(timeLimit);
    if (onLine != null) say = onLine;
    final stopped = Completer<CliResult>();
    return CliRun(
      Future.any([Future.sync(() => answer(line)), stopped.future]),
      stop: () {
        cancelled++;
        stopped.completeError(const CliCancelled());
      },
    );
  }
}

/// A service that is only here.
final class FakeDaemonService implements DaemonService {
  /// Creates the service, which is not [service] installed at first.
  FakeDaemonService([this.service]);

  /// What is installed; null for nothing.
  InstalledService? service;

  /// Whether the system says that it runs.
  bool runs = false;

  @override
  Future<InstalledService?> installed() async => service;

  @override
  Future<bool> isRunning() async => runs;
}
