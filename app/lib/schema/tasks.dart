import 'package:kinhin_schema/kinhin_schema.dart';

// The daemon's own types say what a task and a run are: `ConfiguredTask`, `TaskListReply`, `TaskDetailReply`,
// `TaskLogReply` and `TaskRunRecord`. Here is what they do not say themselves, and at the end what only a newer daemon can answer.

/// The settings of a task as values that the app compares. A value that this version does not know stays as it is.
extension TaskSettings on ConfiguredTask {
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

  /// Whether it went wrong, so that it is worth another try.
  bool get hasFailed => status == TaskRunRecordStatus.failed || status == TaskRunRecordStatus.timedOut;
}

/// What a daemon can do with a task besides showing and running it. Each needs methods that came later.
enum TaskWork {
  /// Add and change tasks, with a look at one before it is saved.
  save,

  /// Try a task, and say which of its tools are there.
  check,
}

/// Whether a check found a tool.
enum ToolState {
  /// It is there.
  found,

  /// It is not there.
  missing,

  /// The run ended before the check came to it.
  unknown,
}

/// A tool that a check looked for.
final class CheckedTool {
  /// Creates the entry.
  const CheckedTool(this.command, this.state, {this.version});

  /// The command.
  final String command;

  /// Whether it is there.
  final ToolState state;

  /// What it says its version is.
  final String? version;
}

/// What a check found.
final class TaskCheckReport {
  /// Creates the report.
  const TaskCheckReport({
    required this.checkedAt,
    required this.tools,
    required this.runState,
    this.exitCode,
    this.logTail = const [],
  });

  /// When it ended.
  final DateTime checkedAt;

  /// The tools that the command uses.
  final List<CheckedTool> tools;

  /// How the run ended.
  final TaskRunRecordStatus runState;

  /// The exit code of the run, if it got that far.
  final int? exitCode;

  /// The last lines of the run.
  final List<String> logTail;

  /// Whether every tool was there and the run ended well.
  bool get succeeded =>
      runState == TaskRunRecordStatus.succeeded && tools.every((tool) => tool.state == ToolState.found);
}

/// A tool that a file or folder needs.
final class NeededTool {
  /// Creates the entry.
  const NeededTool(this.command, {this.spec, this.verify, this.calledAs});

  /// The command.
  final String command;

  /// What installs it, such as `node@22`; null when the catalog does not have it.
  final String? spec;

  /// The command that proves it is there.
  final String? verify;

  /// The word in the script that needs it; null when the folder's files do.
  final String? calledAs;
}

/// The answer of `task_analyze`: a task made from a file or folder.
final class TaskAnalysis {
  /// Creates the answer.
  const TaskAnalysis({required this.task, this.languages = const [], this.tools = const [], this.warnings = const []});

  /// The task it proposes.
  final ConfiguredTask task;

  /// The languages in it.
  final List<String> languages;

  /// The tools it needs.
  final List<NeededTool> tools;

  /// What to know before adding the task, in the daemon's words.
  final List<String> warnings;
}

/// The answer of `task_preview`: what the daemon thinks of a task that is not saved.
final class TaskPreview {
  /// Creates the answer.
  const TaskPreview({this.problem, this.nextRuns = const [], this.storedSecrets = const {}});

  /// Why it would not be saved, in the daemon's words; null when it would.
  final String? problem;

  /// The next times it would run, at most three.
  final List<DateTime> nextRuns;

  /// Which of its Keychain items have a value already.
  final Set<String> storedSecrets;
}
