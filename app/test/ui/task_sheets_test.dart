import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_isolation_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/models/task_draft.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/state/task_form_controller.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/components/choices.dart';
import 'package:kinhin_app/ui/components/copy_button.dart';
import 'package:kinhin_app/ui/components/fields.dart';
import 'package:kinhin_app/ui/components/job_panel.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

Finder _button(String label) =>
    find.descendant(of: find.byType(AppSheet), matching: find.widgetWithText(AppButton, label));

/// The text field with the label or hint [name].
Finder _field(String name) => find.widgetWithText(AppTextField, name);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String name, String text, {int at = 0}) async {
  final field = find.descendant(of: _field(name).at(at), matching: find.byType(EditableText));
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump(TaskFormController.pause);
  await tester.pumpAndSettle();
}

/// Takes [option] in the select that shows [shown].
Future<void> _select(WidgetTester tester, String shown, String option) async {
  await _tap(tester, find.descendant(of: find.byType(AppSheet), matching: find.text(shown)).last);
  await _tap(tester, find.widgetWithText(MenuItemButton, option).last);
}

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop();
  });

  // As high as the whole form, so that a test does not have to scroll to look.
  const tall = Size(1000, 2400);

  Future<void> openSheet(WidgetTester tester, String button, {Size size = tall}) async {
    await openApp(tester, client, size: size, desktop: desktop);
    await goTo(tester, Section.tasks);
    await tester.tap(find.widgetWithText(AppButton, button));
    await tester.pumpAndSettle();
  }

  Future<void> openForm(WidgetTester tester) => openSheet(tester, 'New Task…');

  Future<void> openEdit(WidgetTester tester, String name) async {
    await openApp(tester, client, size: tall, desktop: desktop);
    await goTo(tester, Section.tasks);
    shellOf(tester).showTask(name);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, 'Edit…').first);
    await tester.pumpAndSettle();
  }

  ConfiguredTask saved(String name) => client.tasks.saved.singleWhere((task) => task.name == name);

  group('New Task', () {
    testWidgets('says what is missing, then adds the task', (tester) async {
      await openForm(tester);
      expect(find.textContaining('Next: '), findsOneWidget);
      expect(find.text('Enter a name.'), findsNothing);
      await _tap(tester, _button('Add Task'));
      expect(find.text('Enter a name.'), findsOneWidget);
      expect(find.text('Enter a command or script.'), findsOneWidget);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', './report.sh');
      await _tap(tester, _button('Add Task'));
      expect(find.byType(AppSheet), findsNothing);
      expect(find.text('report'), findsOneWidget);
      expect(saved('report').run, './report.sh');
    });

    testWidgets('shows in a small window what keeps it from being saved', (tester) async {
      await openSheet(tester, 'New Task…', size: const Size(700, 500));
      final body = find.descendant(of: find.byType(AppSheet), matching: find.byType(SingleChildScrollView)).first;
      await tester.drag(body, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name.').hitTestable(), findsNothing);
      await tester.tap(_button('Add Task'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name.').hitTestable(), findsOneWidget);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'true');
      client.connection.failOnce = const DaemonRefused('config.yaml is read-only');
      await tester.tap(_button('Add Task'));
      await tester.pumpAndSettle();
      expect(find.textContaining('config.yaml is read-only').hitTestable(), findsOneWidget);
    });

    testWidgets('gives the reason of the daemon and stays open', (tester) async {
      await openForm(tester);
      await _type(tester, 'Name', 'db-vacuum');
      await _type(tester, 'Command or script', 'true');
      expect(find.textContaining("a task named 'db-vacuum' already exists"), findsOneWidget);
      await _type(tester, 'Name', 'report');
      client.connection.failOnce = const DaemonRefused('config.yaml is read-only');
      await _tap(tester, _button('Add Task'));
      expect(find.textContaining('config.yaml is read-only'), findsOneWidget);
      await _tap(tester, _button('Cancel'));
      expect(find.byType(AppSheet), findsNothing);
      expect(client.tasks.saved.any((task) => task.name == 'report'), isFalse);
    });

    testWidgets('takes a cron expression with a zone, an interval, or no schedule', (tester) async {
      await openForm(tester);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'true');
      await _select(tester, 'Every day at 02:00', 'Cron expression');
      await _type(tester, 'Cron expression', '0 2');
      expect(find.textContaining('needs 5 fields'), findsOneWidget);
      await _type(tester, 'Cron expression', '5 4 * * *');
      await _select(tester, 'Europe/Berlin', 'Asia/Tokyo');
      await _tap(tester, _button('Add Task'));
      final cron = saved('report').schedule!;
      expect((cron.cron, cron.timeZone), ('5 4 * * *', 'Asia/Tokyo'));
    });

    testWidgets('has the rest of the schedule and the limits', (tester) async {
      await openForm(tester);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'true');
      await _tap(tester, find.text('Queue'));
      await _tap(tester, find.text('Run once on wake'));
      await _tap(tester, find.byTooltip('Timeout (min): more'));
      await _tap(tester, find.byTooltip('Retries: more'));
      await _select(tester, 'Every day at 02:00', 'Every…');
      expect(find.text('Time zone'), findsNothing);
      await _type(tester, 'Interval (for example 30m or 6h)', 'often');
      await _tap(tester, _button('Add Task'));
      expect(find.text('Enter a number and a unit, such as 30m or 6h.'), findsOneWidget);
      await _type(tester, 'Interval (for example 30m or 6h)', '30m');
      await _tap(tester, _button('Add Task'));
      final task = saved('report');
      expect(task.schedule!.every, '30m');
      expect(
        (task.whenOverlapping, task.whenMissed, task.timeout.inMinutes, task.retries),
        (ConfigTaskConcurrency.queue, ConfigTaskMissed.runOnce, 35, 1),
      );
    });

    testWidgets('a task by hand has no schedule to be late for', (tester) async {
      await openForm(tester);
      await _select(tester, 'Every day at 02:00', 'By hand');
      await tester.pump(TaskFormController.pause);
      await tester.pumpAndSettle();
      expect(find.text('If the previous run is still going'), findsNothing);
      expect(find.textContaining('Next: '), findsNothing);
    });

    testWidgets('each isolation asks for what it needs', (tester) async {
      await openForm(tester);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'true');
      await _tap(tester, find.text('Container'));
      await _type(tester, 'Image (optional)', 'xcode');
      await _tap(tester, find.text('Docker'));
      expect(find.textContaining('A Docker task gets its secrets as files only'), findsOneWidget);
      await _tap(tester, find.text('Sandboxed'));
      expect(find.text('Inspect HTTPS needs a network host.'), findsOneWidget);
      await _tap(tester, find.text('Node'));
      await _tap(tester, find.text('Inspect HTTPS'));
      await _type(tester, 'Network hosts (optional)', 'github.com');
      await _tap(tester, _button('Add Task'));
      final task = saved('report');
      expect(
        (task.runtime, task.profile, task.inspectTls, task.network.single),
        (ConfigTaskRuntime.sandboxed, ConfigTaskProfile.node, true, 'github.com'),
      );
    });

    testWidgets('no isolation needs a yes', (tester) async {
      await openForm(tester);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'true');
      await _tap(tester, find.text('None'));
      expect(find.textContaining('None runs as your user with full access'), findsOneWidget);
      expect(find.textContaining('Env needs Isolation VM or Sandboxed'), findsOneWidget);
      expect(tester.widget<AppButton>(_button('Check')).onPressed, isNull, reason: 'a check is a run');
      await _tap(tester, _button('Add Task'));
      expect(find.text('Confirm that this task is not isolated.'), findsOneWidget);
      await _tap(tester, find.text('I understand this task is not isolated'));
      await _tap(tester, _button('Add Task'));
      expect(saved('report').isolation, ConfigTaskIsolation.none);
    });

    testWidgets('says whether the sandbox users are there', (tester) async {
      client.host.system = HostSystem.macos;
      await openForm(tester);
      await _tap(tester, find.text('Sandboxed'));
      expect(find.text('The sandbox users are installed.'), findsOneWidget);
      client.isolation.users = sandboxUsers(installed: false, ok: false, fix: 'sudo kinhin sandbox setup');
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(find.textContaining("The sandbox users aren't installed."), findsOneWidget);
      expect(find.text('sudo kinhin sandbox setup'), findsOneWidget);
      expect(_button('Copy command'), findsOneWidget);
      client.isolation.users = null;
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      final unknown = find.textContaining('Not checked: the daemon does not say whether the sandbox users');
      expect(unknown, findsOneWidget);
      client.isolation.users = sandboxUsers();
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(unknown, findsNothing);
      client.isolation.isUnknown = true;
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(unknown, findsOneWidget);
      expect(find.text('The sandbox users are installed.'), findsNothing, reason: 'it may no longer be so');
      await _tap(tester, find.descendant(of: find.byType(AppSheet), matching: find.text('VM')));
      expect(find.byType(CopyButton), findsNothing);
    });

    testWidgets('hides the value of a variable, also after it was shown', (tester) async {
      await openForm(tester);
      final field = find.descendant(of: _field('Value'), matching: find.byType(EditableText));
      bool hidden() => tester.widget<EditableText>(field).obscureText;
      await _type(tester, 'Value', 'production');
      expect(hidden(), isTrue);
      await _tap(tester, find.descendant(of: _field('Value'), matching: find.byTooltip('Show value')));
      expect(hidden(), isFalse);
      await _tap(tester, _field('Name').first);
      expect(hidden(), isTrue);
      await _tap(tester, find.descendant(of: _field('Value'), matching: find.byTooltip('Show value')));
      await _tap(tester, find.byTooltip('Hide value'));
      expect(hidden(), isTrue);
    });

    testWidgets('variables and secrets get their own lines', (tester) async {
      await openForm(tester);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'true');
      await _type(tester, 'Value', 'production');
      await _type(tester, 'Paste value', 'hunter2');
      await _tap(tester, _button('Add Task'));
      expect(find.text('Each environment variable needs a name.'), findsOneWidget);
      expect(find.text('Each secret needs a name.'), findsOneWidget);
      // The first "Name" is the task's own.
      await _type(tester, 'Name', 'APP_ENV', at: 1);
      await _type(tester, 'Name', 'TOKEN', at: 2);
      await _tap(tester, find.text('Also set as an environment variable'));
      await _tap(tester, _button('Add variable'));
      await _tap(tester, find.byTooltip('Remove variable').last);
      await _tap(tester, _button('Add secret'));
      expect(_field('Paste value'), findsNWidgets(2));
      await _tap(tester, find.byTooltip('Remove secret').last);
      expect(_field('Paste value'), findsOneWidget);
      await _tap(tester, _button('Add Task'));
      final task = saved('report');
      expect(task.env, {'APP_ENV': 'production'});
      expect((task.secrets['TOKEN']!.item, task.secrets['TOKEN']!.env), ('report-TOKEN', true));
      expect(client.tasks.secrets['report-TOKEN'], 'hunter2');
    });

    testWidgets('says whether a secret has a value already', (tester) async {
      await openForm(tester);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'true');
      await _type(tester, 'Name', 'TOKEN', at: 2);
      expect(find.text('missing'), findsOneWidget);
      await _type(tester, 'report-TOKEN', 'slack-token');
      expect(find.text('stored'), findsOneWidget);
    });

    testWidgets('a check runs the draft once, and its answer goes with a change', (tester) async {
      client.tasks.holdChecks = true;
      await openForm(tester);
      await _type(tester, 'Name', 'report');
      await _type(tester, 'Command or script', 'pnpm test');
      await _tap(tester, _button('Check'));
      expect(find.text('Checking on the runner…'), findsOneWidget);
      expect(tester.widget<AppButton>(_button('Add Task')).onPressed, isNull);
      client.tasks.holdChecks = false;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('missing pnpm · the run failed (exit 127)'), findsOneWidget);
      await _type(tester, 'Command or script', 'npm test');
      expect(find.textContaining('Not checked yet.'), findsOneWidget);
    });

    testWidgets('a chosen file or folder fills the form in', (tester) async {
      await openForm(tester);
      await _tap(tester, _button('Choose a File or Folder…'));
      await _tap(tester, _button('Choose a File or Folder…'));
      expect(find.text('Choose a File…'), findsNothing, reason: 'a second click closes the menu');
      await _tap(tester, _button('Choose a File or Folder…'));
      await _tap(tester, find.text('Choose a File…'));
      expect(find.text('Language'), findsNothing, reason: 'the user changed their mind');
      desktop.choice = '/Users/me/web-app';
      await _tap(tester, _button('Choose a File or Folder…'));
      final reading = Completer<void>();
      client.tasks.reading = reading.future;
      await _tap(tester, find.text('Choose a Folder…'));
      expect(find.text('Reading the source…'), findsOneWidget);
      expect(tester.widget<AppButton>(_button('Add Task')).onPressed, isNull);
      reading.complete();
      await tester.pumpAndSettle();
      for (final text in const [
        '/Users/me/web-app', 'TypeScript', 'node@22 · detected', 'pnpm@9 · the script calls pnpm', //
        'the script calls acme-lint', 'Not in the catalog, so no task can install them: acme-lint', 'web-app',
        'pnpm install && pnpm test',
      ]) {
        expect(find.text(text), findsAtLeast(1), reason: text);
      }
      client.tasks.analysis = TaskAnalyzeReply(
        task: taskWith(name: 'x', run: 'make\nmake test'),
        languages: const [],
        tools: const [],
        warnings: const [],
      );
      await _tap(tester, _button('Choose a File or Folder…'));
      await _tap(tester, find.text('Choose a File…'));
      expect(find.textContaining('No tool was detected'), findsOneWidget);
      await _tap(tester, _button('Choose a File or Folder…'));
      client.connection.failOnce = const DaemonRefused('cannot read it');
      await tester.tap(find.text('Choose a File…'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot read it'), findsOneWidget);
    });

    testWidgets('another machine gets only what it has', (tester) async {
      client.host.system = HostSystem.linux;
      await openForm(tester);
      expect(find.text('Tart VM'), findsNothing);
      expect(find.textContaining('of this Mac'), findsNothing);
      expect(find.text('Secret name'), findsOneWidget);
      expect(find.text('If this machine was asleep at the time'), findsOneWidget);
      await _tap(tester, find.text('Sandboxed'));
      expect(find.text('Xcode'), findsNothing);
      expect(find.textContaining('Runs in the sandbox as you'), findsOneWidget);
      expect(find.textContaining('Only isolation strict can also set secrets'), findsOneWidget);
      await _tap(tester, find.text('None'));
      expect(find.textContaining('unless this task needs your own files.'), findsOneWidget);
    });
  });

  group('Edit', () {
    testWidgets('changes the task and keeps it open under its new name', (tester) async {
      await openEdit(tester, 'weekly-release-notes');
      expect(find.text('Edit weekly-release-notes'), findsOneWidget);
      expect(find.text('Mondays at 09:00'), findsOneWidget);
      expect(find.text('stored'), findsAtLeast(1));
      await _type(tester, 'Name', 'release-notes');
      await _type(tester, 'Paste value', 'hunter2', at: 1);
      await _tap(tester, _button('Save'));
      expect(shellOf(tester).openTask, 'release-notes');
      expect(find.text('release-notes'), findsAtLeast(1));
      expect(client.tasks.secrets['release-token'], 'hunter2');
      expect(client.tasks.saved, hasLength(5));
    });

    testWidgets('of a shared Mac sandbox says who can read the secrets', (tester) async {
      await openEdit(tester, 'sync-assets');
      expect(find.textContaining('Only isolation strict can also set secrets'), findsOneWidget);
    });
  });

  group('Run a Command', () {
    testWidgets('runs once and shows the output', (tester) async {
      await openSheet(tester, 'Run a Command…');
      expect(tester.widget<AppButton>(_button('Run')).onPressed, isNull);
      await tester.enterText(find.byType(EditableText), ' ./backup.sh ');
      await tester.pumpAndSettle();
      await _select(tester, '30 min', '1 h');
      await _tap(tester, _button('Run'));
      final request = client.jobs.requests.single;
      expect(request.kind, JobKind.runCommand);
      expect(request.arguments, {
        'arguments': ['/bin/sh', '-c', './backup.sh'],
        'timeoutSeconds': 3600,
      });
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.textContaining('Starting…\nDone.'), findsOneWidget);
      await tester.tap(find.byType(EditableText).first);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(client.jobs.requests, hasLength(2));
      await _tap(tester, _button('Close'));
      expect(find.byType(AppSheet), findsNothing);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('says why it did not run', (tester) async {
      client.host.system = HostSystem.linux;
      await openSheet(tester, 'Run a Command…');
      await tester.enterText(find.byType(EditableText), 'true');
      await tester.pumpAndSettle();
      client.connection.failOnce = const DaemonRefused('bubblewrap is not installed');
      await _tap(tester, _button('Run'));
      expect(find.text("Couldn't run the command"), findsOneWidget);
    });

    testWidgets('shows the command that went on while the app was closed', (tester) async {
      client.jobs.output[JobKind.runCommand] = List.filled(50, 'copying');
      await client.jobs.start(const JobRequest(JobKind.runCommand));
      await openSheet(tester, 'Run a Command…');
      expect(find.text('Working…'), findsOneWidget);
      await _tap(tester, find.descendant(of: find.byType(JobPanel), matching: _button('Cancel')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Cancelled.'), findsOneWidget);
    });

    testWidgets('is not there on Windows, which has no sandbox', (tester) async {
      client.host.system = HostSystem.windows;
      await openApp(tester, client, size: tall, desktop: desktop);
      await goTo(tester, Section.tasks);
      expect(find.text('Run a Command…'), findsNothing);
    });
  });

  /// Opens a sheet of the page in any language: with [button] in the page, and then fills it with [then].
  Future<void> Function(WidgetTester) sheet(int button, {String? task, Future<void> Function(WidgetTester)? then}) =>
      (tester) async {
        await goTo(tester, Section.tasks);
        if (task != null) shellOf(tester).showTask(task);
        await tester.pumpAndSettle();
        await _tap(tester, find.byType(AppButton).at(button));
        await then?.call(tester);
      };
  FakeKinhinClient demo() => FakeKinhinClient(DemoFleet.running);
  Future<void> tryToSave(WidgetTester tester) async {
    await _tap(tester, find.descendant(of: find.byType(AppSheet), matching: find.byType(AppButton)).last);
  }

  testLayout('New Task', demo, open: sheet(0, then: tryToSave));
  testLayout('Edit of a VM task', demo, open: sheet(1, task: 'weekly-release-notes'));
  testLayout('Edit of a sandboxed task', demo, open: sheet(1, task: 'nightly-backup'));
  testLayout('Edit of a task without isolation', demo, open: sheet(1, task: 'legacy-script'));
  testLayout(
    'New Task without sandbox users',
    () => demo()
      ..host.system = HostSystem.macos
      ..isolation.users = sandboxUsers(installed: false, ok: false, fix: 'sudo kinhin sandbox setup'),
    open: sheet(
      0,
      then: (tester) async {
        final modes = tester.widget<AppSegments<TaskMode>>(find.byType(AppSegments<TaskMode>));
        modes.onChanged!(TaskMode.sandboxed);
        await tester.pumpAndSettle();
      },
    ),
  );
  testLayout('Run a Command', demo, open: sheet(1));
}
