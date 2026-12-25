import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

// The daemon's own types say what a task, a run and a check are: `ConfiguredTask`, `TaskListReply`, `TaskDetailReply`,
// `TaskLogReply`, `TaskRunRecord`, `TaskAnalyzeReply` and `TaskCheckResult`. Here is what they do not say themselves.

/// The settings of a task as values that the app compares. A value that this version does not know stays as it is.
extension TaskSettings on ConfiguredTask {
  /// Whether [other] says the same in every field.
  bool isSameAs(ConfiguredTask other) => jsonEncode(this) == jsonEncode(other);

  /// How strongly it is kept apart, as `config.yaml` asks for it. Where it really runs is its `place`.
  ConfigTaskIsolation get level => ConfigTaskIsolation(isolation);

  /// Where it runs; null for the default of its [level].
  ConfigTaskRuntime? get runsIn => runtime == null ? null : ConfigTaskRuntime(runtime!);

  /// What the sandbox allows, when it runs in one.
  ConfigTaskProfile get allows => ConfigTaskProfile(profile);

  /// What happens when it is due while an earlier run is still going.
  ConfigTaskConcurrency get whenOverlapping => ConfigTaskConcurrency(concurrency);

  /// What happens to a run that was due while the daemon was not there.
  ConfigTaskMissed get whenMissed => ConfigTaskMissed(missed);

  /// How long a run may take.
  Duration get timeout => Duration(seconds: timeoutSeconds);
}

/// A task with the daemon's default for everything that is left out.
ConfiguredTask taskWith({
  required String name,
  required String run,
  ConfiguredTaskSchedule? schedule,
  ConfigTaskRuntime? runtime,
  String? image,
  ConfigTaskIsolation isolation = ConfigTaskIsolation.strict,
  ConfigTaskProfile profile = ConfigTaskProfile.generic,
  Duration timeout = const Duration(hours: 1),
  int retries = 0,
  ConfigTaskConcurrency concurrency = ConfigTaskConcurrency.forbid,
  ConfigTaskMissed missed = ConfigTaskMissed.skip,
  Map<String, String> env = const {},
  Map<String, ConfiguredTaskSecret> secrets = const {},
  List<String> network = const [],
  bool inspectTls = false,
  List<String> artifacts = const [],
  List<String> allowRead = const [],
  bool notify = true,
  bool masked = false,
}) => ConfiguredTask(
  name: name,
  run: run,
  schedule: schedule,
  runtime: runtime?.raw,
  image: image,
  isolation: isolation.raw,
  profile: profile.raw,
  timeoutSeconds: timeout.inSeconds,
  retries: retries,
  concurrency: concurrency.raw,
  missed: missed.raw,
  env: env,
  secrets: secrets,
  network: network,
  inspectTls: inspectTls,
  artifacts: artifacts,
  allowRead: allowRead,
  notify: notify,
  masked: masked,
);

const _units = {'w': 604800, 'd': 86400, 'h': 3600, 'm': 60, 's': 1};

/// The interval of a schedule.
extension TaskInterval on ConfiguredTaskSchedule {
  /// The interval as `config.yaml` writes it, such as `6h`; null for a cron expression.
  String? get every => switch (everySeconds) {
    null => null,
    // The largest unit that divides it: seconds always do.
    final seconds =>
      _units.entries
          .where((unit) => seconds % unit.value == 0 && (seconds >= unit.value || unit.value == 1))
          .map((unit) => '${seconds ~/ unit.value}${unit.key}')
          .first,
  };
}

/// The seconds of an interval such as `30m` or `6h`; null when [text] is none.
int? intervalSeconds(String text) => switch (RegExp(r'^(\d{1,9})([wdhms])$').firstMatch(text.trim())) {
  final match? => int.parse(match[1]!) * _units[match[2]!]!,
  null => null,
};

/// The times of the daemon on the clock of this machine.
extension TaskTime on Iso8601Date {
  /// This time in the zone of this machine.
  DateTime get local => toDateTime().toLocal();
}

/// What the app asks of a run.
extension TaskRunView on TaskRunRecord {
  /// Whether it is going.
  bool get isRunning => status == TaskRunRecordStatus.running;

  /// Whether it has not begun, because it waits for a free slot. The daemon counts it as running all the same.
  bool get isWaiting => isRunning && waitingFor != null;

  /// Whether it went wrong, so that it is worth another try.
  bool get hasFailed => status == TaskRunRecordStatus.failed || status == TaskRunRecordStatus.timedOut;
}

/// What the app asks of a task in the list.
extension TaskRunCounts on TaskListReplyTask {
  /// How many runs wait for a free slot.
  int get waitingRuns => waiting ?? 0;

  /// How many runs are at work. The daemon's `running` also counts those that wait.
  int get workingRuns => running - waitingRuns;
}

/// What a daemon can do with a task besides showing and running it. Each needs methods that came later.
enum TaskWork {
  /// Add and change tasks, with a look at one before it is saved.
  save,

  /// Propose a task made from a file or folder.
  analyze,

  /// Try a task, and say which of its tools are there.
  check,
}
