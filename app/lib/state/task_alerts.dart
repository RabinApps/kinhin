import 'package:kinhin_schema/kinhin_schema.dart';

/// Finds the tasks that went wrong since the last look, so that each run is told once.
///
/// It follows the daemon, which tells its webhooks of the same: a task that is on, that has `notify`, and whose newest
/// run failed, took too long or was missed. A check is a try, so nobody is interrupted for it.
final class TaskAlerts {
  /// The runs that went wrong and are known. Null until the first answer: those are history.
  Set<String>? _known;

  /// The runs in [list] that went wrong and are new.
  List<TaskRunRecord> observe(TaskListReply list) {
    final known = _known;
    final fresh = [
      if (known != null)
        for (final task in list.tasks)
          if (task.lastRun case final run?
              when _failures.contains(run.status) &&
                  !known.contains(run.id) &&
                  task.enabled &&
                  task.task.notify &&
                  run.trigger != TaskRunRecordTrigger.check)
            run,
    ];
    // Also those that nobody hears of, so that a task which is switched on later does not tell of an old run. An id never
    // comes back, so all of them are kept.
    _known = {
      ...?known,
      for (final task in list.tasks)
        if (task.lastRun case final run? when _failures.contains(run.status)) run.id,
    };
    return fresh;
  }

  static const _failures = [TaskRunRecordStatus.failed, TaskRunRecordStatus.timedOut, TaskRunRecordStatus.missed];
}
