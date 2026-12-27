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
  String placeWord(TaskListReplyTaskPlace place) => switch (place) {
    TaskListReplyTaskPlace.virtualMachine => tasks.places.vm,
    TaskListReplyTaskPlace.docker => tasks.places.docker,
    TaskListReplyTaskPlace.sandboxUser => tasks.places.sandboxUser,
    TaskListReplyTaskPlace.sandboxYou => tasks.places.sandboxYou,
    TaskListReplyTaskPlace.unisolated => tasks.places.unisolated,
    TaskListReplyTaskPlace.unavailable => tasks.places.unavailable,
    // A newer daemon has a place that this version does not know.
    _ => place.raw,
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
  String runStateWord(TaskRunRecordStatus? state) => switch (state) {
    null => tasks.states.neverRun,
    TaskRunRecordStatus.running => tasks.states.running,
    TaskRunRecordStatus.succeeded => tasks.states.succeeded,
    TaskRunRecordStatus.failed => tasks.states.failed,
    TaskRunRecordStatus.timedOut => tasks.states.timedOut,
    TaskRunRecordStatus.cancelled => tasks.states.cancelled,
    TaskRunRecordStatus.skipped => tasks.states.skipped,
    TaskRunRecordStatus.missed => tasks.states.missed,
    _ => state!.raw,
  };

  /// How [run] stands: also that it waits, which its status does not say. Null for a task that never ran.
  String runWord(TaskRunRecord? run) => run != null && run.isWaiting ? tasks.states.waiting : runStateWord(run?.status);

  /// What started a run.
  String triggerWord(TaskRunRecordTrigger trigger) => switch (trigger) {
    TaskRunRecordTrigger.schedule => tasks.triggers.schedule,
    TaskRunRecordTrigger.manual => tasks.triggers.manual,
    TaskRunRecordTrigger.catchUp => tasks.triggers.catchUp,
    TaskRunRecordTrigger.check => tasks.triggers.check,
    _ => trigger.raw,
  };

  /// Why a run did not succeed: in this app's words where it has them, else in the daemon's.
  String runReason(TaskRunRecordReason reason) => switch (reason) {
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.exited, :final code?) => tasks.reasons.exited(code: code),
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.timedOut, :final limitSeconds?) => tasks.reasons.timedOut(
      limit: runTime(Duration(seconds: limitSeconds)),
    ),
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.cancelled) => tasks.states.cancelled,
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.interrupted) => tasks.reasons.interrupted,
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.overlapped) => tasks.reasons.overlapped,
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.queueFull) => tasks.reasons.queueFull,
    TaskRunRecordReason(kind: TaskRunRecordReasonKind.missed, :final count?, :final since?) => tasks.reasons.missed(
      n: count,
      time: since.local.toIso8601String().substring(0, 16).replaceFirst('T', ' '),
    ),
    _ => reason.message,
  };

  /// What the user should know before adding the task that the daemon proposes on a machine with [system]. A daemon from
  /// before the kinds has only its own words.
  List<String> analysisWarnings(TaskAnalyzeReply analysis, HostSystem system) => switch (analysis.warningReasons) {
    final reasons? => [for (final reason in reasons) analysisWarning(reason, system)],
    null => analysis.warnings,
  };

  /// One of them: in this app's words where it has them, else in the daemon's.
  String analysisWarning(TaskAnalyzeReplyWarning warning, HostSystem system) {
    final t = tasks.form.source.warnings;
    final onMac = system == HostSystem.macos;
    final names = warning.names?.join(', ');
    return switch (warning) {
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.noCommand) => t.noCommand,
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.unknownTools) when names != null => t.unknownTools(
        names: names,
      ),
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.noRemote) => onMac ? t.noRemote : t.noRemoteOther,
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.nothingDetected) => t.nothingDetected,
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.notAShellScript, :final language?) => t.notAShellScript(
        language: language,
      ),
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.configUnreadable) => t.configUnreadable,
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.environmentVariables) when names != null =>
        onMac ? t.environmentVariables(names: names) : t.environmentVariablesOther(names: names),
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.xcodeImage, :final image?) => t.xcodeImage(
        image: image,
      ),
      TaskAnalyzeReplyWarning(
        kind: TaskAnalyzeReplyWarningKind.xcodeBaseImage,
        :final image?,
        xcodeVersion: final version?,
      ) =>
        t.xcodeBaseImageVersion(image: image, version: version),
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.xcodeBaseImage, :final image?) => t.xcodeBaseImage(
        image: image,
      ),
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.xcodeNeedsMac) => t.xcodeNeedsMac,
      TaskAnalyzeReplyWarning(kind: TaskAnalyzeReplyWarningKind.hiddenCredential) => t.hiddenCredential,
      _ => warning.message,
    };
  }

  /// What to say about a run that went wrong or printed nothing.
  String runMessage(TaskRunRecord run) => switch (run.reason) {
    final reason? => runReason(reason),
    null => runStateWord(run.status),
  };

  /// When a task runs by itself. A cron schedule without a zone follows the clock of the daemon's machine, which is in
  /// [localZone].
  String scheduleText(ConfiguredTaskSchedule? schedule, {required String? localZone}) => switch (schedule) {
    ConfiguredTaskSchedule(:final every?) => tasks.schedule.every(time: every),
    ConfiguredTaskSchedule(:final cron?, :final timeZone) => switch (timeZone ?? localZone) {
      final zone? => tasks.schedule.inZone(schedule: cronText(cron), zone: zone),
      null => cronText(cron),
    },
    _ => tasks.schedule.byHand,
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
  String exitText(TaskRunRecord run) => switch (run) {
    TaskRunRecord(status: TaskRunRecordStatus.timedOut) => tasks.history.timeout,
    TaskRunRecord(:final exitCode?) => '$exitCode',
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

  /// Why the run of a check did not work, where its summary does not say it already.
  String? checkReason(TaskCheckResult report) => switch (report.runReason) {
    null ||
    TaskRunRecordReason(
      kind: TaskRunRecordReasonKind.exited || TaskRunRecordReasonKind.timedOut || TaskRunRecordReasonKind.cancelled,
    ) => null,
    final reason => runReason(reason),
  };

  /// What a proposal fills in.
  String proposedField(ProposedField field) => switch (field) {
    ProposedField.command => tasks.settings.command,
    ProposedField.isolation => tasks.settings.isolation,
    ProposedField.image => runtimesPage.poolSheet.image,
    ProposedField.profile => tasks.form.profile,
    ProposedField.network => tasks.settings.network,
    ProposedField.timeout => tasks.settings.timeout,
  };

  /// Whether a check found a tool, with its version.
  String toolText(TaskCheckResultTool tool) => switch (tool) {
    TaskCheckResultTool(state: TaskCheckResultToolState.found, :final version?) => tasks.check.foundVersion(
      version: version,
    ),
    TaskCheckResultTool(state: TaskCheckResultToolState.found) => tasks.check.found,
    TaskCheckResultTool(state: TaskCheckResultToolState.missing) => tasks.check.missing,
    TaskCheckResultTool(state: TaskCheckResultToolState.unchecked) => tasks.check.unknown,
    TaskCheckResultTool(:final state) => state.raw,
  };

  /// What a check found, in one line.
  String checkSummary(TaskCheckResult report) {
    final t = tasks.check.summary;
    final missing = [
      for (final tool in report.tools)
        if (tool.state == TaskCheckResultToolState.missing) tool.command,
    ];
    final found = report.tools.where((tool) => tool.state == TaskCheckResultToolState.found).length;
    final unknown = report.tools.length - missing.length - found;
    final problems = [
      if (missing.isNotEmpty) t.missing(tools: missing.join(', ')),
      if (unknown > 0) t.notProbed(n: unknown),
    ];
    return t.both(
      tools: switch (report.tools.length) {
        _ when problems.isNotEmpty => problems.join(', '),
        0 => t.noTools,
        1 => t.oneFound,
        final count => t.allFound(n: count),
      },
      run: switch (report.runStatus) {
        TaskRunRecordStatus.succeeded => t.succeeded,
        TaskRunRecordStatus.failed => t.failed(code: report.exitCode ?? '?'),
        TaskRunRecordStatus.timedOut => t.timedOut,
        TaskRunRecordStatus.cancelled => t.cancelled,
        TaskRunRecordStatus.skipped => t.skipped,
        TaskRunRecordStatus.running => t.running,
        TaskRunRecordStatus.missed => t.missed,
        _ => runStateWord(report.runStatus),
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
  final TaskListReplyTaskPlace place;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppBadge(
      context.t.placeWord(place),
      color: switch (place) {
        TaskListReplyTaskPlace.virtualMachine => colors.ok,
        TaskListReplyTaskPlace.sandboxUser => colors.accentText,
        TaskListReplyTaskPlace.docker || TaskListReplyTaskPlace.sandboxYou => null,
        TaskListReplyTaskPlace.unisolated => colors.error,
        _ => colors.warn,
      },
    );
  }
}

/// The badge that says how a run stands or ended.
class RunStateBadge extends StatelessWidget {
  /// Creates the badge; a null [run] is a task that never ran.
  const RunStateBadge(this.run, {super.key});

  /// The run.
  final TaskRunRecord? run;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AppBadge(
      context.t.runWord(run),
      color: switch (run?.status) {
        TaskRunRecordStatus.running when run!.isWaiting => null,
        TaskRunRecordStatus.running => colors.accentText,
        TaskRunRecordStatus.succeeded => colors.ok,
        TaskRunRecordStatus.failed || TaskRunRecordStatus.timedOut => colors.error,
        TaskRunRecordStatus.missed => colors.warn,
        _ => null,
      },
    );
  }
}
