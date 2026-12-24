import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/schedule_shape.dart';
import '../../../models/task_draft.dart';
import '../../../models/task_template.dart';
import '../../../schema/host_info.dart';
import '../../../schema/tasks.dart';
import '../../components/basics.dart';
import '../../theme/colors.dart';

/// The words of the Tasks page and its sheets.
extension TaskText on Translations {
  /// Where a task runs.
  String placeWord(TaskPlace place) => switch (place) {
    TaskPlace.virtualMachine => tasks.places.vm,
    TaskPlace.docker => tasks.places.docker,
    TaskPlace.sandboxUser => tasks.places.sandboxUser,
    TaskPlace.sandboxYou => tasks.places.sandboxYou,
    TaskPlace.unisolated => tasks.places.unisolated,
    TaskPlace.unavailable => tasks.places.unavailable,
  };

  /// A mode of the form.
  String modeWord(TaskMode mode) => switch (mode) {
    TaskMode.virtualMachine => tasks.places.vm,
    TaskMode.docker => tasks.places.docker,
    TaskMode.sandboxed => tasks.places.sandboxed,
    TaskMode.none => tasks.form.modeNone,
  };

  /// The name of a template.
  String templateName(TaskTemplate template) => switch (template) {
    TaskTemplate.dependencyAudit => tasks.gallery.dependencyAudit.name,
    TaskTemplate.staleBranches => tasks.gallery.staleBranches.name,
    TaskTemplate.outdatedDependencies => tasks.gallery.outdatedDependencies.name,
    TaskTemplate.endpointUptime => tasks.gallery.endpointUptime.name,
    TaskTemplate.certificateExpiry => tasks.gallery.certificateExpiry.name,
    TaskTemplate.apiReport => tasks.gallery.apiReport.name,
    TaskTemplate.repositoryMirror => tasks.gallery.repositoryMirror.name,
    TaskTemplate.aiReview => tasks.gallery.aiReview.name,
  };

  /// What a template does on a machine with [system].
  String templatePurpose(TaskTemplate template, HostSystem system) => switch (template) {
    TaskTemplate.dependencyAudit => tasks.gallery.dependencyAudit.purpose,
    TaskTemplate.staleBranches => tasks.gallery.staleBranches.purpose,
    TaskTemplate.outdatedDependencies => tasks.gallery.outdatedDependencies.purpose,
    TaskTemplate.endpointUptime => tasks.gallery.endpointUptime.purpose,
    TaskTemplate.certificateExpiry => tasks.gallery.certificateExpiry.purpose,
    TaskTemplate.apiReport when system != HostSystem.macos => tasks.gallery.apiReport.purposeOther,
    TaskTemplate.apiReport => tasks.gallery.apiReport.purpose,
    TaskTemplate.repositoryMirror => tasks.gallery.repositoryMirror.purpose,
    TaskTemplate.aiReview => tasks.gallery.aiReview.purpose,
  };

  /// The label of a template's field on a machine with [system].
  String templateField(TemplateField field, HostSystem system) => switch (field) {
    TemplateField.repository => tasks.gallery.fields.repository,
    TemplateField.level => tasks.gallery.fields.level,
    TemplateField.staleDays => tasks.gallery.fields.staleDays,
    TemplateField.url => tasks.gallery.fields.url,
    TemplateField.status => tasks.gallery.fields.status,
    TemplateField.host => tasks.gallery.fields.host,
    TemplateField.warnDays => tasks.gallery.fields.warnDays,
    TemplateField.reportUrl => tasks.gallery.fields.reportUrl,
    TemplateField.tokenItem when system != HostSystem.macos => tasks.gallery.fields.tokenItemOther,
    TemplateField.tokenItem => tasks.gallery.fields.tokenItem,
    TemplateField.program => tasks.gallery.fields.program,
    TemplateField.programRef => tasks.gallery.fields.programRef,
    TemplateField.ollama => tasks.gallery.fields.ollama,
    TemplateField.decisionModel => tasks.gallery.fields.decisionModel,
    TemplateField.reviewModel => tasks.gallery.fields.reviewModel,
  };

  /// What a template's field has to hold. The level is chosen, so it is always right.
  String? templateProblem(TemplateField field) => switch (field) {
    TemplateField.repository || TemplateField.program => tasks.gallery.problems.repository,
    TemplateField.level => null,
    TemplateField.url || TemplateField.reportUrl => tasks.gallery.problems.url,
    TemplateField.staleDays => tasks.gallery.problems.days(max: 3650),
    TemplateField.warnDays => tasks.gallery.problems.days(max: 365),
    TemplateField.status => tasks.gallery.problems.status,
    TemplateField.host => tasks.gallery.problems.host,
    TemplateField.tokenItem => tasks.gallery.problems.item,
    TemplateField.programRef => tasks.gallery.problems.ref,
    TemplateField.ollama => tasks.gallery.problems.ollama,
    TemplateField.decisionModel || TemplateField.reviewModel => tasks.gallery.problems.model,
  };

  /// How a run ended; null for no run yet.
  String runStateWord(TaskRunState? state) => switch (state) {
    null => tasks.states.neverRun,
    TaskRunState.running => tasks.states.running,
    TaskRunState.succeeded => tasks.states.succeeded,
    TaskRunState.failed => tasks.states.failed,
    TaskRunState.timedOut => tasks.states.timedOut,
    TaskRunState.cancelled => tasks.states.cancelled,
    TaskRunState.skipped => tasks.states.skipped,
    TaskRunState.missed => tasks.states.missed,
  };

  /// What started a run.
  String triggerWord(TaskTrigger trigger) => switch (trigger) {
    TaskTrigger.schedule => tasks.triggers.schedule,
    TaskTrigger.manual => tasks.triggers.manual,
    TaskTrigger.catchUp => tasks.triggers.catchUp,
    TaskTrigger.check => tasks.triggers.check,
  };

  /// Why a run did not succeed.
  String runReason(TaskRunReason reason) => switch (reason) {
    RunExited(:final code) => tasks.reasons.exited(code: code),
    RunTimedOut(:final limit) => tasks.reasons.timedOut(limit: runTime(limit)),
    RunInterrupted() => tasks.reasons.interrupted,
    RunOverlapped() => tasks.reasons.overlapped,
    RunQueueFull() => tasks.reasons.queueFull,
    RunsMissed(:final count, :final since) => tasks.reasons.missed(
      n: count,
      time: since.toIso8601String().substring(0, 16).replaceFirst('T', ' '),
    ),
    RunFailed(:final message) => message,
  };

  /// What to say about a run that went wrong or printed nothing.
  String runMessage(TaskRun run) => switch (run.reason) {
    final reason? => runReason(reason),
    null => runStateWord(run.state),
  };

  /// When a task runs by itself.
  String scheduleText(TaskSchedule? schedule) => switch (schedule) {
    null => tasks.schedule.byHand,
    IntervalSchedule(:final every) => tasks.schedule.every(time: every),
    CronSchedule(:final expression, :final timeZone) => tasks.schedule.inZone(
      schedule: cronText(expression),
      zone: timeZone,
    ),
  };

  /// A cron expression in words, or itself when there is no short way to say it.
  String cronText(String expression) {
    final t = tasks.schedule;
    final shape = ScheduleShape.of(expression);
    String at(AtTime shape) => clock(shape.hour, shape.minute);
    return switch (shape) {
      null => expression,
      EveryMinutes(:final minutes) => t.every(time: tasks.time.minutes(m: minutes)),
      Hourly() => t.hourly,
      Daily() => t.daily(time: at(shape)),
      Weekdays() => t.weekdays(time: at(shape)),
      Monthly() => t.monthly(time: at(shape)),
      Weekly(:final day) => [
        t.days.sunday,
        t.days.monday,
        t.days.tuesday,
        t.days.wednesday,
        t.days.thursday,
        t.days.friday,
        t.days.saturday,
      ][day](time: at(shape)),
    };
  }

  /// A time of the day, such as 02:00.
  String clock(int hour, int minute) => '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';

  /// How long until [time], in its largest unit.
  String untilText(DateTime time, {required DateTime now}) => switch (time.difference(now)) {
    <= Duration.zero || Duration(inMinutes: 0) => tasks.time.now,
    Duration(inHours: 0, :final inMinutes) => tasks.time.inMinutes(n: inMinutes),
    Duration(inDays: 0, :final inHours) => tasks.time.inHours(n: inHours),
    Duration(:final inDays) => tasks.time.inDays(n: inDays),
  };

  /// How long something took or may take.
  String runTime(Duration time) {
    final (h, m, s) = (time.inHours, time.inMinutes % 60, time.inSeconds % 60);
    return switch ((h, m, s)) {
      (0, 0, _) => tasks.time.seconds(s: s),
      (0, _, 0) => tasks.time.minutes(m: m),
      (0, _, _) => tasks.time.minutesSeconds(m: m, s: s),
      (_, 0, _) => tasks.time.hours(h: h),
      _ => tasks.time.hoursMinutes(h: h, m: m),
    };
  }

  /// A file's size, in steps of 1000 as the file managers count.
  String fileSize(int bytes) {
    String scaled(double value) => value < 10 ? value.toStringAsFixed(1).replaceFirst('.0', '') : '${value.round()}';
    return switch (bytes) {
      < 1000 => tasks.bytes.b(n: bytes),
      < 1000000 => tasks.bytes.kb(n: scaled(bytes / 1000)),
      < 1000000000 => tasks.bytes.mb(n: scaled(bytes / 1000000)),
      _ => tasks.bytes.gb(n: scaled(bytes / 1000000000)),
    };
  }

  /// What a run returned: its exit code, or that it took too long.
  String exitText(TaskRun run) => switch (run) {
    TaskRun(state: TaskRunState.timedOut) => tasks.history.timeout,
    TaskRun(:final exitCode?) => '$exitCode',
    _ => '—',
  };

  /// What a task does when it is due while an earlier run is going.
  String overlapText(ConfigTaskConcurrency value) => switch (value) {
    ConfigTaskConcurrency.forbid => tasks.overlap.skip,
    ConfigTaskConcurrency.queue => tasks.overlap.queue,
    ConfigTaskConcurrency.allow => tasks.overlap.both,
    _ => value.raw,
  };

  /// What a task does about a missed run.
  String missedText(ConfigTaskMissed value) => switch (value) {
    ConfigTaskMissed.skip => tasks.whenMissed.skip,
    ConfigTaskMissed.runOnce => tasks.whenMissed.runOnce,
    _ => value.raw,
  };

  /// Whether a check found a tool, with its version.
  String toolText(CheckedTool tool) => switch (tool) {
    CheckedTool(state: ToolState.found, :final version?) => tasks.check.foundVersion(version: version),
    CheckedTool(state: ToolState.found) => tasks.check.found,
    CheckedTool(state: ToolState.missing) => tasks.check.missing,
    CheckedTool(state: ToolState.unknown) => tasks.check.unknown,
  };

  /// What a check found, in one line.
  String checkSummary(TaskCheckReport report) {
    final t = tasks.check.summary;
    List<String> having(ToolState state) => [
      for (final tool in report.tools)
        if (tool.state == state) tool.command,
    ];
    final missing = having(ToolState.missing);
    final unknown = having(ToolState.unknown);
    final problems = [
      if (missing.isNotEmpty) t.missing(tools: missing.join(', ')),
      if (unknown.isNotEmpty) t.notProbed(n: unknown.length),
    ];
    return t.both(
      tools: switch (report.tools.length) {
        _ when problems.isNotEmpty => problems.join(', '),
        0 => t.noTools,
        1 => t.oneFound,
        final count => t.allFound(n: count),
      },
      run: switch (report.runState) {
        TaskRunState.succeeded => t.succeeded,
        TaskRunState.failed => t.failed(code: report.exitCode ?? '?'),
        TaskRunState.timedOut => t.timedOut,
        TaskRunState.cancelled => t.cancelled,
        TaskRunState.skipped => t.skipped,
        TaskRunState.running => t.running,
        TaskRunState.missed => t.missed,
      },
    );
  }
}

/// The words of dates, which need the language's own order.
extension TaskDates on BuildContext {
  /// The day and time of [time]: with a word for today and yesterday.
  String dayAndTime(DateTime time, {required DateTime now}) {
    final t = this.t.tasks.time;
    final clock = this.t.clock(time.hour, time.minute);
    int day(DateTime it) =>
        DateTime.utc(it.year, it.month, it.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return switch (day(now) - day(time)) {
      0 => t.today(time: clock),
      1 => t.yesterday(time: clock),
      _ => t.dayAt(day: MaterialLocalizations.of(this).formatMediumDate(time), time: clock),
    };
  }
}

/// The badge that says how a task is kept apart.
class PlaceBadge extends StatelessWidget {
  /// Creates the badge.
  const PlaceBadge(this.place, {super.key});

  /// Where the task runs.
  final TaskPlace place;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppBadge(
      context.t.placeWord(place),
      color: switch (place) {
        TaskPlace.virtualMachine => colors.ok,
        TaskPlace.sandboxUser => colors.accentText,
        TaskPlace.docker || TaskPlace.sandboxYou => null,
        TaskPlace.unisolated => colors.error,
        TaskPlace.unavailable => colors.warn,
      },
    );
  }
}

/// The badge that says how a run ended.
class RunStateBadge extends StatelessWidget {
  /// Creates the badge; a null [state] is a task that never ran.
  const RunStateBadge(this.state, {super.key});

  /// How it ended.
  final TaskRunState? state;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppBadge(
      context.t.runStateWord(state),
      color: switch (state) {
        TaskRunState.running => colors.accentText,
        TaskRunState.succeeded => colors.ok,
        TaskRunState.failed || TaskRunState.timedOut => colors.error,
        TaskRunState.missed => colors.warn,
        null || TaskRunState.cancelled || TaskRunState.skipped => null,
      },
    );
  }
}
