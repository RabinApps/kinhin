import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/desktop/desktop.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/background_job.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/sheets/workflow_test_sheet.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

const _path = '/web/.github/workflows/ci.yml';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AppButton, label);

Future<void> _show(WidgetTester tester) async {
  showWorkflowTest(tester.element(find.byType(AppShell))).ignore();
  await tester.pumpAndSettle();
}

/// Lets a test of three jobs end.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpAndSettle();
}

void main() {
  late FakeKinhinClient client;
  late FakeDesktop desktop;
  setUp(() {
    client = FakeKinhinClient(DemoFleet.running);
    desktop = FakeDesktop()..choice = _path;
  });

  testWidgets('asks for a file, tests all its jobs, and finds the test again', (tester) async {
    await openApp(tester, client, desktop: desktop);
    await _show(tester);
    expect(find.text(_path), findsOneWidget);
    expect(find.text('CI'), findsOneWidget);
    expect(find.text('pending'), findsNWidgets(3));
    expect(find.textContaining('with a copy of /web, including .git and files such as .env'), findsOneWidget);
    await tester.tap(_button('Run Workflow'));
    await tester.pump();
    await tester.pump();
    expect(find.text('running'), findsOneWidget);
    expect(tester.widget<AppButton>(_button('Choose Workflow File…')).onPressed, isNull);
    await _wait(tester);
    expect(find.text('✓ 42s'), findsOneWidget);
    expect(find.text('✓ 1m 11s'), findsOneWidget);
    await _tap(tester, _button('Done'));
    expect(find.byType(AppSheet), findsNothing);
    await _show(tester);
    expect(find.text('✓ 42s'), findsOneWidget);
    expect(_button('Run again'), findsOneWidget);
  });

  testWidgets('says of a job that it cannot run here before the test starts', (tester) async {
    client.pipelines.workflowJobs = const [
      WorkflowReadJob(id: 'ios', name: 'ios', runsOn: 'macos-latest', steps: 2, unsupported: 'needs a Mac'),
    ];
    await openApp(tester, client, desktop: desktop);
    await _show(tester);
    expect(find.text('needs a Mac'), findsOneWidget);
  });

  testWidgets('tests one job alone', (tester) async {
    await openApp(tester, client, desktop: desktop);
    await _show(tester);
    await _tap(tester, find.text('All jobs'));
    await _tap(tester, find.widgetWithText(MenuItemButton, 'lint'));
    expect(find.text('pending'), findsOneWidget);
    await tester.tap(_button('Run Workflow'));
    await _wait(tester);
    expect(client.jobs.requests.single.arguments, {'path': _path, 'job': 'lint'});
    await _tap(tester, find.text('lint').first);
    await _tap(tester, find.widgetWithText(MenuItemButton, 'All jobs'));
    expect(find.text('✓ 9s'), findsOneWidget);
    expect(find.text('pending'), findsNWidgets(2));
  });

  testWidgets('says what failed, and what a test here cannot run', (tester) async {
    client.jobs.errors[JobKind.testWorkflow] = '1 job failed';
    client.pipelines.workflowResult = const WorkflowTestStatus(
      path: '',
      outcome: WorkflowTestOutcome.failed,
      jobs: [
        WorkflowTestJob(id: 'build', name: 'build', state: PipelineStepState.failed, durationSeconds: 8),
        WorkflowTestJob(id: 'test', name: 'test', state: PipelineStepState.skipped),
      ],
      notices: ['services are not started'],
      unsupportedSkips: [],
    );
    await openApp(tester, client, desktop: desktop);
    await _show(tester);
    await tester.tap(_button('Run Workflow'));
    await _wait(tester);
    expect(find.text('1 failed'), findsOneWidget);
    expect(find.text('✗ 8s'), findsOneWidget);
    expect(find.text('– Skipped'), findsOneWidget);
    expect(find.text('services are not started'), findsOneWidget);
    client.jobs.errors.clear();
    client.pipelines.workflowResult = const WorkflowTestStatus(
      path: '',
      outcome: WorkflowTestOutcome.partial,
      jobs: [WorkflowTestJob(id: 'build', name: 'build', state: PipelineStepState.succeeded)],
      notices: ['ios: needs a Mac', '2 skipped'],
      unsupportedSkips: ['ios: needs a Mac', 'deploy: needs a token'],
    );
    await _tap(tester, _button('Run again'));
    await _wait(tester);
    expect(find.text('partial — 2 skipped as unsupported'), findsOneWidget);
    expect(find.text('ios: needs a Mac\ndeploy: needs a token\n2 skipped'), findsOneWidget);
    expect(find.text('✓ Succeeded'), findsOneWidget);
  });

  testWidgets('says why a file cannot be read or a test does not start', (tester) async {
    await openApp(tester, client, desktop: desktop..choice = '/web/readme.md');
    await _show(tester);
    expect(find.text('/web/readme.md is not a workflow'), findsOneWidget);
    expect(find.text('Run a workflow file locally before pushing'), findsOneWidget);
    expect(_button('Run Workflow'), findsNothing);
    desktop.choice = _path;
    await _tap(tester, _button('Choose Workflow File…'));
    client.failure = const DaemonRefused('no container runtime');
    await _tap(tester, _button('Run Workflow'));
    expect(find.text('no container runtime'), findsOneWidget);
  });

  testWidgets('a file without jobs has nothing to run, and no choice changes nothing', (tester) async {
    client.pipelines.workflowJobs = const [];
    await openApp(tester, client, desktop: desktop);
    await _show(tester);
    expect(find.text('No jobs to run'), findsOneWidget);
    expect(_button('Run Workflow'), findsNothing);
    desktop.choice = null;
    await _tap(tester, _button('Choose Workflow File…'));
    expect(find.text(_path), findsOneWidget);
  });

  testLayout(
    'Test a workflow',
    () => FakeKinhinClient(DemoFleet.running),
    open: (tester) async {
      (tester.element(find.byType(AppShell)).read<Desktop>() as FakeDesktop).choice = _path;
      await _show(tester);
      await tester.tap(find.byType(AppButton).hitTestable().at(1));
      await _wait(tester);
    },
  );
}
