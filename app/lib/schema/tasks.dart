import 'package:kinhin_schema/kinhin_schema.dart';

/// When a task runs by itself.
sealed class TaskSchedule {
  const TaskSchedule();
}

/// At the times of a cron expression.
final class CronSchedule extends TaskSchedule {
  /// Creates the schedule.
  const CronSchedule(this.expression, {required this.timeZone});

  /// Five fields: minute, hour, day of the month, month, day of the week.
  final String expression;

  /// The IANA name of the zone whose clock counts.
  final String timeZone;
}

/// Again and again after the same time.
final class IntervalSchedule extends TaskSchedule {
  /// Creates the schedule.
  const IntervalSchedule(this.every);

  /// A number and a unit, such as `30m` or `6h`.
  final String every;
}

/// One entry of `secrets:`. The value is never here: it goes to the daemon and does not come back.
final class TaskSecret {
  /// Creates the entry.
  const TaskSecret({required this.item, this.env = false});

  /// Where the daemon keeps the value: the name of the Keychain item.
  final String item;

  /// Whether the run also gets the value as an environment variable.
  final bool env;
}

/// One entry of `tasks:` in `config.yaml`.
final class TaskDefinition {
  /// Creates the entry. What is left out gets the daemon's default.
  const TaskDefinition({
    required this.name,
    required this.run,
    this.schedule,
    this.runtime,
    this.image,
    this.isolation = ConfigTaskIsolation.strict,
    this.profile = ConfigTaskProfile.generic,
    this.timeout = const Duration(hours: 1),
    this.retries = 0,
    this.concurrency = ConfigTaskConcurrency.forbid,
    this.missed = ConfigTaskMissed.skip,
    this.env = const {},
    this.secrets = const {},
    this.network = const [],
    this.inspectTls = false,
    this.artifacts = const [],
    this.allowRead = const [],
    this.notify = true,
  });

  /// Its name, which no other task has.
  final String name;

  /// The command or script.
  final String run;

  /// When it runs; null for a task that only runs by hand.
  final TaskSchedule? schedule;

  /// Where it runs; null for the default of its [isolation].
  final ConfigTaskRuntime? runtime;

  /// The image of its VM or container; null for the default one.
  final String? image;

  /// How strongly it is kept apart.
  final ConfigTaskIsolation isolation;

  /// What the sandbox allows, when it runs in one.
  final ConfigTaskProfile profile;

  /// How long a run may take.
  final Duration timeout;

  /// How often a failed run is tried again.
  final int retries;

  /// What happens when it is due while an earlier run is still going.
  final ConfigTaskConcurrency concurrency;

  /// What happens to a run that was due while the daemon was not there.
  final ConfigTaskMissed missed;

  /// Plain variables.
  final Map<String, String> env;

  /// Secrets by the name that the run sees.
  final Map<String, TaskSecret> secrets;

  /// The hosts that a sandboxed run may reach.
  final List<String> network;

  /// Whether the sandbox decrypts HTTPS to those hosts.
  final bool inspectTls;

  /// What is copied out after a run.
  final List<String> artifacts;

  /// What a sandboxed run may read besides its own folder.
  final List<String> allowRead;

  /// Whether a failed or missed run raises an alert.
  final bool notify;
}

/// Where the daemon really runs a task. It knows the machine, so the app never works this out from the settings.
enum TaskPlace {
  /// A fresh VM or Apple container.
  virtualMachine,

  /// A fresh Docker container.
  docker,

  /// The sandbox, as a separate user.
  sandboxUser,

  /// The sandbox, as the user of the daemon.
  sandboxYou,

  /// Nothing keeps it apart.
  unisolated,

  /// This machine cannot run it with the isolation it asks for.
  unavailable,
}

/// How a run ended, or that it has not.
enum TaskRunState {
  /// It is going.
  running,

  /// It ended well.
  succeeded,

  /// It ended with an error.
  failed,

  /// It took too long and was stopped.
  timedOut,

  /// The user stopped it.
  cancelled,

  /// It was due while an earlier run was going.
  skipped,

  /// It was due while the daemon was not there.
  missed,
}

/// What started a run.
enum TaskTrigger {
  /// The schedule.
  schedule,

  /// The user.
  manual,

  /// The daemon, to make up for a missed run.
  catchUp,

  /// A check.
  check,
}

/// Why a run did not succeed.
sealed class TaskRunReason {
  const TaskRunReason();
}

/// Its command returned an error.
final class RunExited extends TaskRunReason {
  /// Creates the reason.
  const RunExited(this.code);

  /// The exit code.
  final int code;
}

/// It took longer than it may.
final class RunTimedOut extends TaskRunReason {
  /// Creates the reason.
  const RunTimedOut(this.limit);

  /// How long it may take.
  final Duration limit;
}

/// The daemon ended while it was going.
final class RunInterrupted extends TaskRunReason {
  /// Creates the reason.
  const RunInterrupted();
}

/// An earlier run was still going.
final class RunOverlapped extends TaskRunReason {
  /// Creates the reason.
  const RunOverlapped();
}

/// Too many runs were waiting already.
final class RunQueueFull extends TaskRunReason {
  /// Creates the reason.
  const RunQueueFull();
}

/// The daemon was not there when it was due.
final class RunsMissed extends TaskRunReason {
  /// Creates the reason.
  const RunsMissed(this.count, {required this.since});

  /// How many times it was due.
  final int count;

  /// The first of those times.
  final DateTime since;
}

/// Anything else.
final class RunFailed extends TaskRunReason {
  /// Creates the reason.
  const RunFailed(this.message);

  /// The daemon's own words.
  final String message;
}

/// A file that was copied out of a run.
final class TaskArtifact {
  /// Creates the entry.
  const TaskArtifact(this.path, {this.bytes});

  /// Its path in the run's folder.
  final String path;

  /// Its size; null when the file is gone.
  final int? bytes;
}

/// One run of a task.
final class TaskRun {
  /// Creates the entry.
  const TaskRun({
    required this.id,
    required this.task,
    required this.trigger,
    required this.startedAt,
    required this.state,
    this.endedAt,
    this.attempts = 1,
    this.exitCode,
    this.reason,
    this.artifacts = const [],
  });

  /// The daemon's name for it.
  final String id;

  /// The task's name.
  final String task;

  /// What started it.
  final TaskTrigger trigger;

  /// When it started.
  final DateTime startedAt;

  /// When it ended; null while it is going.
  final DateTime? endedAt;

  /// How it ended.
  final TaskRunState state;

  /// The attempts so far, with the first one.
  final int attempts;

  /// The exit code of its command, if that ended.
  final int? exitCode;

  /// Why it did not succeed.
  final TaskRunReason? reason;

  /// What it left.
  final List<TaskArtifact> artifacts;

  /// Whether it went wrong, so that it is worth another try.
  bool get hasFailed => state == TaskRunState.failed || state == TaskRunState.timedOut;
}

/// A task with what the scheduler knows about it.
final class TaskSummary {
  /// Creates the entry.
  const TaskSummary({
    required this.task,
    required this.place,
    this.enabled = true,
    this.nextRun,
    this.lastRun,
    this.running = 0,
  });

  /// Its settings.
  final TaskDefinition task;

  /// Where it runs.
  final TaskPlace place;

  /// Whether the schedule starts it.
  final bool enabled;

  /// When it runs next; null when nothing is planned.
  final DateTime? nextRun;

  /// The newest run, which may still be going.
  final TaskRun? lastRun;

  /// How many of its runs are going.
  final int running;
}

/// The answer of `task_list`.
final class TaskList {
  /// Creates the answer.
  const TaskList({
    required this.tasks,
    required this.succeeded,
    required this.failed,
    required this.missed,
    required this.timeZones,
    required this.localTimeZone,
    this.missedRun,
  });

  /// The tasks, in the order of `config.yaml`.
  final List<TaskSummary> tasks;

  /// The runs of the last 24 hours that ended well.
  final int succeeded;

  /// The runs of the last 24 hours that went wrong.
  final int failed;

  /// The runs of the last 24 hours that did not take place.
  final int missed;

  /// The newest run of the last 24 hours that was missed, or that made up for a missed one.
  final TaskRun? missedRun;

  /// The IANA names of the zones that a schedule can use.
  final List<String> timeZones;

  /// The zone of the daemon's machine.
  final String localTimeZone;
}

/// The answer of `task_detail`.
final class TaskDetail {
  /// Creates the answer.
  const TaskDetail({required this.summary, required this.runs, this.storedSecrets = const {}});

  /// The task.
  final TaskSummary summary;

  /// Its runs, the newest first.
  final List<TaskRun> runs;

  /// Which of its Keychain items have a value.
  final Set<String> storedSecrets;
}

/// The answer of `task_log`.
final class TaskLog {
  /// Creates the answer.
  const TaskLog(this.lines, {this.truncated = false});

  /// The newest lines, at most 500.
  final List<String> lines;

  /// Whether there were older ones.
  final bool truncated;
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
  final TaskRunState runState;

  /// The exit code of the run, if it got that far.
  final int? exitCode;

  /// The last lines of the run.
  final List<String> logTail;

  /// Whether every tool was there and the run ended well.
  bool get succeeded => runState == TaskRunState.succeeded && tools.every((tool) => tool.state == ToolState.found);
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
  final TaskDefinition task;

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
