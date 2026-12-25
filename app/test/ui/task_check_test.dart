import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/tasks.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/state/task_form_controller.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';
import '../support/form_driver.dart';
import '../support/recorded_daemon.dart';

const _running = 'Checking on the runner…';

/// Checks and sources in the forms of a task: how a check is stopped, and what a source replaces.
void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    client.tasks.holdChecks = true;
    desktop = FakeDesktop();
  });
  const tall = Size(1000, 2600);

  /// Asks for the report again.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  Finder inSheet(Finder what) => find.descendant(of: find.byType(AppSheet), matching: what);

  Future<void> openForm(WidgetTester tester) async {
    await openApp(tester, client, size: tall, desktop: desktop);
    await goTo(tester, Section.tasks);
    await press(tester, buttonNamed('New Task…'));
    await tester.enterText(fieldNamed('Name').first, 'report');
    await typeInto(tester, 'Command or script', 'pnpm test');
    await tester.pump(TaskFormController.pause);
    await tester.pumpAndSettle();
  }

  Future<void> startCheck(WidgetTester tester) async {
    await openForm(tester);
    await press(tester, inSheet(buttonNamed('Check')));
    expect(find.text(_running), findsOneWidget);
  }

  Future<void> chooseFolder(WidgetTester tester) async {
    desktop.choice = '/home/me/web-app';
    await press(tester, buttonNamed('Choose a File or Folder…'));
    await press(tester, find.text('Choose a Folder…'));
  }

  testWidgets('says before it starts that a check is a real run', (tester) async {
    await openForm(tester);
    expect(find.textContaining('Not checked yet.'), findsOneWidget);
    expect(inSheet(find.textContaining('A check is a real run')), findsOneWidget);
  });

  testWidgets('a check in the form can be stopped', (tester) async {
    await startCheck(tester);
    await press(tester, buttonNamed('Cancel check'));
    await wait(tester);
    expect(find.textContaining('the run was cancelled'), findsOneWidget);
    expect(buttonNamed('Cancel check'), findsNothing);
    expect(canPress(tester, 'Add Task'), isTrue);
  });

  testWidgets('a daemon that goes away during a check is said, and so is the end of it', (tester) async {
    await startCheck(tester);
    client.connection.failure = const DaemonNotRunning();
    await wait(tester);
    expect(find.textContaining("the daemon isn't running"), findsAtLeast(1));
    expect(find.text(_running), findsOneWidget, reason: 'nobody knows that it ended');
    client.connection.failure = null;
    client.connection.failOnce = const DaemonRefused('there is no report of a check: the daemon was restarted');
    await wait(tester);
    expect(find.text(_running), findsNothing);
    expect(find.textContaining('the daemon was restarted'), findsOneWidget);
    expect(canPress(tester, 'Add Task'), isTrue);
  });

  testWidgets('closing the form asks, and stops the check', (tester) async {
    await startCheck(tester);
    await press(tester, inSheet(buttonNamed('Cancel')));
    expect(find.text('Stop the check?'), findsOneWidget);
    await press(tester, find.descendant(of: find.byType(AppDialog), matching: buttonNamed('Cancel')));
    expect(find.text(_running), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Stop the check?'), findsOneWidget);
    await press(tester, buttonNamed('Stop and Close'));
    expect(find.byType(AppSheet), findsNothing);
    await wait(tester);
    await expectLater(client.tasks.cancel('check-1'), throwsA(isA<DaemonRefused>()), reason: 'it is stopped already');
  });

  testWidgets('a form without a check closes at once', (tester) async {
    await openForm(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsNothing);
  });

  testWidgets('the check of a task without isolation needs a yes too', (tester) async {
    client.host.system = HostSystem.linux;
    await openForm(tester);
    await press(tester, find.text('None'));
    expect(tester.widget<AppButton>(inSheet(buttonNamed('Check'))).onPressed, isNull);
    await press(tester, find.text('I understand this task is not isolated'));
    await press(tester, inSheet(buttonNamed('Check')));
    expect(client.tasks.checked!.task.isolation, ConfigTaskIsolation.none);
    client.tasks.holdChecks = false;
    await wait(tester);

    // The next command is another one.
    client.tasks.analysis = TaskAnalyzeReply(
      task: taskWith(name: 'x', run: 'make', isolation: ConfigTaskIsolation.none),
      languages: const [],
      tools: const [],
      warnings: const [],
    );
    await chooseFolder(tester);
    expect(find.textContaining('Not checked yet.'), findsOneWidget);
    expect(tester.widget<AppButton>(inSheet(buttonNamed('Check'))).onPressed, isNull);
  });

  testWidgets('a check without the value of a secret says which, and one with it does not store it', (tester) async {
    client.tasks.holdChecks = false;
    await openForm(tester);
    await tester.enterText(fieldNamed('Name').at(2), 'TOKEN');
    await tester.pump(TaskFormController.pause);
    await press(tester, inSheet(buttonNamed('Check')));
    expect(find.textContaining('secrets not stored: TOKEN (report-TOKEN)'), findsOneWidget);
    expect(client.tasks.checked!.secretValues, isNull);

    await tester.enterText(
      find.descendant(of: find.widgetWithText(TextField, 'Paste value'), matching: find.byType(EditableText)),
      'hunter2',
    );
    await tester.pump(TaskFormController.pause);
    await press(tester, inSheet(buttonNamed('Check')));
    expect(find.textContaining('secrets not stored'), findsNothing);
    expect(client.tasks.secrets.containsKey('report-TOKEN'), isFalse);
    await press(tester, buttonNamed('Add Task'));
    expect(client.tasks.secrets['report-TOKEN'], 'hunter2', reason: 'the form still had it');
  });

  testWidgets('a source says what it replaced, and gives it back', (tester) async {
    await openForm(tester);
    await chooseFolder(tester);
    expect(find.text('pnpm install && pnpm test'), findsOneWidget);
    expect(find.text('The source replaced what you had set: Command.'), findsOneWidget);
    await press(tester, buttonNamed('Put mine back'));
    expect(find.text('pnpm install && pnpm test'), findsNothing);
    expect(find.text('pnpm test'), findsOneWidget);
    expect(find.textContaining('The source replaced'), findsNothing);
    expect(find.text('report'), findsAtLeast(1), reason: 'a typed name stays');
  });

  testWidgets('the check of a saved task is stopped on its page', (tester) async {
    await openApp(tester, client, size: tall);
    await goTo(tester, Section.tasks);
    shellOf(tester).showTask('db-vacuum');
    await tester.pumpAndSettle();
    await press(tester, buttonNamed('Check').last);
    expect(client.tasks.checked!.replaces, 'db-vacuum');
    await press(tester, buttonNamed('Cancel check'));
    await wait(tester);
    expect(find.textContaining('the run was cancelled'), findsOneWidget);
  });

  testWidgets('what the Rust daemon says about a source and a check', (tester) async {
    final daemon = RecordedDaemon.withTasks()..answers.addAll(RecordedDaemon('task_check').answers);
    daemon.answers['task_check_report'] = daemon.answers['report_missing'];
    desktop.choice = '/home/me/src/web';
    await openApp(tester, RpcKinhinClient(daemon), size: tall, desktop: desktop);
    await goTo(tester, Section.tasks);
    await press(tester, buttonNamed('New Task…'));
    await press(tester, buttonNamed('Choose a File or Folder…'));
    await press(tester, find.text('Choose a Folder…'));
    expect(find.text('JavaScript'), findsOneWidget);
    expect(find.text('node@20 · detected'), findsOneWidget);
    expect(find.textContaining('this task runs here with no isolation'), findsOneWidget);
    await press(tester, find.text('I understand this task is not isolated'));
    await press(tester, inSheet(buttonNamed('Check')));
    expect(find.text('missing no-such-tool · the run failed (exit 127)'), findsOneWidget);
    expect(find.textContaining('no-such-tool: not found'), findsOneWidget);
  });

  FakeKinhinClient checking() => client;
  FakeDesktop choosing() => FakeDesktop()..choice = '/home/me/web-app';

  /// Opens the page of a task and starts its check, in any language.
  Future<void> check(WidgetTester tester) async {
    await goTo(tester, Section.tasks);
    shellOf(tester).showTask('db-vacuum');
    await tester.pumpAndSettle();
    await press(tester, buttonNamed(t.tasks.check.button).last);
  }

  /// Opens a form and fills it from a folder, in any language.
  Future<void> source(WidgetTester tester) async {
    await goTo(tester, Section.tasks);
    await press(tester, buttonNamed(t.tasks.newTask));
    await tester.enterText(fieldNamed(t.tasks.form.name).first, 'report');
    await typeInto(tester, t.tasks.form.command, 'make');
    await press(tester, buttonNamed(t.tasks.form.source.choose));
    await press(tester, find.text(t.tasks.form.source.folder));
  }

  testLayout('a check that goes on', checking, open: check);
  testLayout(
    'a check of a daemon that is away',
    checking,
    open: (tester) async {
      await check(tester);
      client.connection.failure = const DaemonNotRunning();
      await wait(tester);
    },
  );
  testLayout('a source that replaced something', checking, desktop: choosing, open: source);
  testLayout(
    'the question before a check is stopped',
    checking,
    desktop: choosing,
    open: (tester) async {
      await source(tester);
      await press(tester, inSheet(buttonNamed(t.tasks.check.button)));
      await press(tester, inSheet(buttonNamed(t.common.cancel)));
      expect(find.text(t.tasks.check.close.title), findsOneWidget);
    },
  );
}
