import 'package:kinhin_app/client/fake/demo_diagnostics.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

/// The start of a config.yaml with a forge that nothing asks, because the fleet stays stopped.
const quietFleet = '''
version: 1
autostart: false
accounts:
  - {name: gitea, forge: gitea, scope: "acme/web", instance: "http://127.0.0.1:9", allow_insecure_http: true}
docker: {image: "debian:12-slim"}
''';

/// Tasks of every kind for a Linux machine: on the machine itself, in a container, and one that it must refuse.
const taskExamples = r'''
tasks:
  - {name: works, run: "echo all good", isolation: none, schedule: {every: 6h}}
  - {name: fails, run: "echo oh no; exit 3", isolation: none}
  - {name: counts, run: "for i in $(seq 1 60); do echo line $i; sleep 1; done", isolation: none}
  - {name: boxed, run: "cat /etc/debian_version; ls /.dockerenv", runtime: docker, image: "debian:12-slim", isolation: shared}
  - {name: walled, run: "echo never", isolation: strict, runtime: tart}
''';

/// A task with invented credentials, which the daemon hides from the app.
const maskedTask = r'''
tasks:
  - name: get
    run: curl https://me:hunter2secret@example.com/x
    isolation: none
    schedule: {cron: "0 2 * * *", timezone: Europe/Berlin}
    env: {PLACE: "https://me:hunter3secret@example.com/y", PLAIN: a}
''';

/// What a check found: a run that ended with [status].
TaskCheckResult checkResult(
  TaskRunRecordStatus status, {
  List<TaskCheckResultTool> tools = const [],
  int? exitCode,
  TaskRunRecordReason? reason,
}) => TaskCheckResult(
  checkedAt: reportDate(DateTime.utc(2026, 7)),
  tools: tools,
  runStatus: status,
  runReason: reason,
  exitCode: exitCode,
  passed: status == TaskRunRecordStatus.succeeded,
  summary: '',
  logTail: const [],
);
