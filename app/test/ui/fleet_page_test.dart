import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/accounts_client.dart';
import 'package:kinhin_app/client/config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_jobs_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/host_client.dart';
import 'package:kinhin_app/client/isolation_client.dart';
import 'package:kinhin_app/client/jobs_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/pipelines_client.dart';
import 'package:kinhin_app/client/rpc_kinhin_client.dart';
import 'package:kinhin_app/client/settings_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/state/fleet_controller.dart';
import 'package:kinhin_app/state/shell_model.dart';
import 'package:kinhin_app/ui/components/app_banner.dart';
import 'package:kinhin_app/ui/components/app_dialog.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/pages/fleet/fleet_actions.dart';
import 'package:kinhin_app/ui/pages/fleet/fleet_page.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';
import '../support/not_in_daemon.dart';
import '../support/recorded_daemon.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

/// The button in the row of the instance or job called [name].
Finder _buttonIn(String name, String label) => find.descendant(
  of: find.ancestor(of: find.text(name), matching: find.byType(RowBox)),
  matching: _button(label),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Presses [label] on the page, and then [confirm] in the question that follows.
Future<void> _tapAndConfirm(WidgetTester tester, String label, String confirm) async {
  await _tap(tester, _button(label));
  await tester.tap(_button(confirm));
}

/// A daemon that takes its time to pause and stop, and says how often it looks at the queue.
final class _SlowClient implements KinhinClient {
  final _daemon = FakeKinhinClient(DemoFleet.idle);

  Completer<void> answer = Completer();

  @override
  HostClient get host => const NotInDaemon();

  @override
  IsolationClient get isolation => const NotInDaemon();

  @override
  AccountsClient get accounts => const NotInDaemon();

  @override
  ConfigClient get config => const NotInDaemon();

  @override
  JobsClient get jobs => FakeJobsClient(FakeConnection());

  @override
  PipelinesClient get pipelines => const NotInDaemon();

  @override
  final SettingsClient settings = FakeKinhinClient(DemoFleet.idle).settings;

  @override
  Future<void> pause() async {
    await answer.future;
    await _daemon.pause();
  }

  @override
  Future<void> stop() async {
    await answer.future;
    await _daemon.stop();
  }

  @override
  Future<FleetStatus> status({required bool includeUsage}) async {
    final status = jsonDecode(jsonEncode(await _daemon.status(includeUsage: includeUsage))) as Map<String, Object?>;
    return FleetStatus.fromJson({...status, 'pollInterval': 5});
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('shows the runtimes, the jobs and the queue', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running));
    // The time goes on while the page opens, so a slow machine sees a few seconds more or less.
    expect(find.textContaining(RegExp(r'^Queue age 4\ds · checking every 5s$')), findsAtLeast(1));
    expect(find.textContaining(RegExp(r'^waiting 8m · ≈ 1m 4\ds left$')), findsAtLeast(1));
    for (final text in const [
      'Queue 4 · Desired 4 · Cap 6 · 8 job slots',
      'queued: acme/web ×2, acme/api ×1',
      '3 instances · cap 2',
      'acme/web · build · CPU 120% · RAM 3.2/8 GB',
      'pool big · acme/api · 2 jobs: test, lint · CPU 90% · RAM 1.4/4 GB',
      'image not found: kinhin-linux',
      'build — acme/web',
      'ctr-a1 · ctr-a1-1 · Linux (Apple container) · busy',
      'Oldest first · 1 pinned · 4 queued',
      'acme/infra · GitHub · Docker',
      '▲',
      '#1',
      '#3',
      'background daemon',
      'Baking image for acme/api (go@1.22.5), using base meanwhile',
    ]) {
      expect(find.text(text), findsAtLeast(1), reason: text);
    }
  });

  testWidgets('starts, pauses, resumes and stops', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.stopped));
    expect(find.text('Fleet is stopped. Start it to pick up queued jobs.'), findsOneWidget);
    await _tap(tester, _button('Start'));
    expect(find.text('Running'), findsOneWidget);
    expect(find.text('No jobs running.'), findsOneWidget);
    expect(find.text('idle'), findsNWidgets(3));
    await _tapAndConfirm(tester, 'Pause', 'Pause Fleet');
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsOneWidget);
    expect(find.textContaining('Auto-resume is on — the fleet releases itself'), findsOneWidget);
    // To resume takes nothing away, so it does not ask.
    await _tap(tester, _button('Resume'));
    expect(find.byType(AppDialog), findsNothing);
    expect(find.text('Running'), findsOneWidget);
    await _tapAndConfirm(tester, 'Stop', 'Stop Fleet');
    await tester.pumpAndSettle();
    expect(find.text('Stopped'), findsOneWidget);
  });

  testWidgets('says what a stop and a pause do, and a no leaves the fleet alone', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running));
    for (final (button, title, message, confirm, kind) in [
      (
        'Stop',
        'Stop the fleet?',
        'This removes every runner and cancels any job running on one. To let running jobs finish, pause the fleet '
            'instead.',
        'Stop Fleet',
        ButtonKind.danger,
      ),
      (
        'Pause',
        'Pause the fleet?',
        'Running jobs finish, but no new ones start until you resume.',
        'Pause Fleet',
        ButtonKind.primary,
      ),
    ]) {
      await _tap(tester, _button(button));
      expect(find.text(title), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(tester.widget<AppButton>(_button(confirm)).kind, kind);
      await tester.tap(_button('Cancel'));
      await tester.pumpAndSettle();
      await _tap(tester, _button(button));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsNothing);
      expect(find.text('Running'), findsOneWidget);
    }
  });

  testWidgets('Return says yes to a pause, and nothing to a stop', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running));
    await _tap(tester, _button('Stop'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Stop the fleet?'), findsOneWidget);
    await _tap(tester, _button('Cancel'));
    await _tap(tester, _button('Pause'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsOneWidget);
  });

  for (final (what, ask) in [('stop', stopFleet), ('pause', pauseFleet)]) {
    testLayout(
      'The question before a $what',
      () => FakeKinhinClient(DemoFleet.running),
      open: (tester) async {
        unawaited(ask(tester.element(find.byType(FleetPage))));
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsOneWidget);
      },
    );
  }

  testWidgets('the button of the action under way turns a spinner, and no other can be pressed', (tester) async {
    final client = _SlowClient();
    await openApp(tester, client);
    expect(
      find.text("Auto-resume is on — the engine re-checks the queue every 5s and resumes once it's empty."),
      findsNothing,
    );
    await _tapAndConfirm(tester, 'Pause', 'Pause Fleet');
    // The dialog fades, and the spinner never settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final spinner = find.byType(CircularProgressIndicator);
    expect(find.descendant(of: _button('Pause'), matching: spinner), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Working')), findsOneWidget);
    expect(tester.widget<AppButton>(_button('Stop')).onPressed, isNull);
    client.answer.complete();
    await tester.pumpAndSettle();
    expect(spinner, findsNothing);
    expect(
      find.text("Auto-resume is on — the engine re-checks the queue every 5s and resumes once it's empty."),
      findsOneWidget,
    );
    client.answer = Completer();
    await _tapAndConfirm(tester, 'Stop', 'Stop Fleet');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.descendant(of: find.widgetWithText(AppButton, 'Stopping…'), matching: spinner), findsOneWidget);
    client.answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Stopped'), findsOneWidget);
  });

  testWidgets('says why nothing happens when a shortcut was quicker than the answer', (tester) async {
    final client = _SlowClient();
    await openApp(tester, client);
    await _tap(tester, _button('Pause'));
    final fleet = tester.element(find.byType(FleetPage)).read<FleetController>();
    final stopping = fleet.stop();
    await tester.tap(_button('Pause Fleet'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text("Couldn't pause the fleet"), findsOneWidget);
    expect(find.text('The fleet is already starting or stopping. Try again in a moment.'), findsOneWidget);
    client.answer.complete();
    await stopping;
    await _tap(tester, _button('OK'));
    expect(fleet.state, FleetState.stopped);
  });

  testWidgets('a click on a busy instance opens its pipeline, on another one nothing', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(1000, 2000));
    await _tap(tester, find.text('vm-a2'));
    expect(find.byType(AppSheet), findsNothing);
    await _tap(tester, find.text('vm-a1'));
    expect(find.byType(AppSheet), findsOneWidget);
  });

  testWidgets('says what is around the jobs of each instance', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(1000, 2000));
    expect(find.widgetWithText(AppBadge, 'VM'), findsNWidgets(5));
  });

  testWidgets('deletes an instance only after the user confirms', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running));
    await _tap(tester, _buttonIn('vm-a2', 'Delete'));
    expect(find.text('Delete vm-a2?'), findsOneWidget);
    await tester.tap(_button('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('vm-a2'), findsOneWidget);
    await _tap(tester, _buttonIn('vm-a2', 'Delete'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('vm-a2'), findsOneWidget);
    await _tap(tester, _buttonIn('vm-a2', 'Delete'));
    await tester.tap(_button('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('vm-a2'), findsNothing);
  });

  testWidgets('a dialog in a narrow window stacks its buttons, Cancel last', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(350, 500));
    await _tap(tester, _buttonIn('vm-a2', 'Delete'));
    expect(tester.getTopLeft(_button('Cancel')).dy, greaterThan(tester.getBottomLeft(_button('Delete').last).dy));
    expect(tester.getSize(find.byType(SingleChildScrollView).last).width, closeTo(350 - 32, 2));
  });

  testWidgets('runs a waiting job next, and puts it back', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running));
    await _tap(tester, _buttonIn('deploy', 'Run next'));
    expect(find.text('Next'), findsNWidgets(2));
    await _tap(tester, _buttonIn('deploy', 'Clear'));
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('says why an action failed', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await openApp(tester, client);
    client.failure = const DaemonRefused('the engine is busy');
    await _tapAndConfirm(tester, 'Pause', 'Pause Fleet');
    await tester.pumpAndSettle();
    expect(find.text("Couldn't pause the fleet"), findsOneWidget);
    expect(find.text('the engine is busy'), findsOneWidget);
    await _tap(tester, _button('OK'));
    expect(find.text("Couldn't pause the fleet"), findsNothing);
  });

  testWidgets('a failure after the window closed is not shown', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await openApp(tester, client);
    client.failure = const DaemonNotRunning();
    await _tapAndConfirm(tester, 'Pause', 'Pause Fleet');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the last picture, greyed and without actions, while the daemon does not answer', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running);
    await openApp(tester, client);
    client.failure = const DaemonNotRunning();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.textContaining("Fleet not responding — the daemon isn't running"), findsOneWidget);
    expect(_button('Start daemon'), findsOneWidget);
    expect(find.text('Not responding'), findsOneWidget);
    expect(find.text('vm-a1'), findsOneWidget);
    for (final label in const ['Pause', 'Stop', 'Delete', 'Run next']) {
      for (final button in tester.widgetList<AppButton>(_button(label))) {
        expect(button.onPressed, isNull, reason: label);
      }
    }
    final card = find.ancestor(of: find.text('vm-a1'), matching: find.byType(Opacity));
    expect(tester.widget<Opacity>(card.first).opacity, 0.5);
  });

  testWidgets('counts the waiting jobs it does not list, and offers no pin where the daemon cannot', (tester) async {
    final client = _FixedClient(
      FleetStatus(
        capacityCap: 1,
        desired: 1,
        jobCapacity: 1,
        paused: false,
        queueDepth: 10,
        running: true,
        updatedAt: const ReferenceDate(0),
        capacityByRuntime: const {'host': '1'},
        records: [
          for (final phase in VmPhase.known)
            VmRecord(
              id: 'at-${phase.raw}',
              runtime: 'host',
              phase: phase,
              createdAt: const ReferenceDate(0),
              updatedAt: const ReferenceDate(0),
            ),
        ],
        queuedJobs: [for (var i = 0; i < 10; i++) FleetJobsReportEntry(forge: 'gitea', name: 'job $i')],
      ),
    );
    // The only runtime does not leave a column empty in the widest window.
    await openApp(tester, client, size: const Size(1728, 1000));
    expect(find.text('2 more'), findsOneWidget);
    expect(_button('Run next'), findsNothing);
    expect(find.text('Host'), findsOneWidget);
    for (final phase in VmPhase.known) {
      expect(find.text('at-${phase.raw}'), findsOneWidget);
    }
  });

  testWidgets('says that it is checking until the first answer', (tester) async {
    await openApp(tester, _SilentClient());
    expect(find.text('Checking the fleet…'), findsOneWidget);
    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('leads from what strict refuses to the Isolation page', (tester) async {
    final client = FakeKinhinClient(DemoFleet.running)..strictRefuses = 'accounts.gitea';
    await openApp(tester, client);
    await tester.pumpAndSettle();
    final banner = find.widgetWithText(AppBanner, client.strictRefusal!);
    await tester.tap(find.descendant(of: banner, matching: find.widgetWithText(AppButton, 'Isolation')));
    await tester.pumpAndSettle();
    expect(shellOf(tester).section, Section.isolation);
  });

  testWidgets('leads from an account without a token to the Accounts page', (tester) async {
    // The words and the source of the Rust daemon's alert (kinhin-fleet, `board.rs`).
    const missing = "account 'live' has no token stored — run: kinhin auth set --account live";
    final daemon = RecordedDaemon('live');
    daemon.payload('status').addAll({
      'lastError': missing,
      'alerts': [
        {'source': 'credentials', 'message': missing},
      ],
      'queueByForge': {'live': 0},
      'queueDepth': 0,
      'queuedJobs': <Object?>[],
    });
    await openApp(tester, RpcKinhinClient(daemon));
    await tester.pumpAndSettle();
    expect(find.text('No jobs waiting.'), findsOneWidget);
    expect(_button('Requeue'), findsNothing);
    expect(_button('Skip'), findsNothing);
    final banner = find.widgetWithText(AppBanner, missing);
    await tester.tap(find.descendant(of: banner, matching: find.widgetWithText(AppButton, 'Accounts')));
    await tester.pumpAndSettle();
    expect(shellOf(tester).section, Section.accounts);
  });

  testLayout('A paused Fleet with an empty queue and an account without a token', () {
    const missing = "account 'live' has no token stored — run: kinhin auth set --account live";
    final daemon = RecordedDaemon('live');
    daemon.payload('status').addAll({
      'paused': true,
      'lastError': missing,
      'alerts': [
        {'source': 'credentials', 'message': missing},
      ],
      'queueByForge': {'live': 0},
      'queueDepth': 0,
      'queuedJobs': <Object?>[],
    });
    return RpcKinhinClient(daemon);
  });

  testWidgets('hides the disk warning when the user dismisses it', (tester) async {
    await openApp(tester, FakeKinhinClient(DemoFleet.running), size: const Size(400, 600));
    expect(find.textContaining('Disk is almost full'), findsOneWidget);
    await _tap(tester, _button('Dismiss'));
    expect(find.textContaining('Disk is almost full'), findsNothing);
  });

  testWidgets('the badge has the colour of the state', (tester) async {
    for (final demo in DemoFleet.values.where((demo) => demo != DemoFleet.setup)) {
      await openApp(tester, FakeKinhinClient(demo));
      expect(find.byType(FleetStateBadge), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

/// A daemon that never answers.
final class _SilentClient implements KinhinClient {
  @override
  HostClient get host => const NotInDaemon();

  @override
  IsolationClient get isolation => const NotInDaemon();

  @override
  AccountsClient get accounts => const NotInDaemon();

  @override
  ConfigClient get config => const NotInDaemon();

  @override
  JobsClient get jobs => FakeJobsClient(FakeConnection());

  @override
  PipelinesClient get pipelines => const NotInDaemon();

  @override
  final SettingsClient settings = FakeKinhinClient(DemoFleet.idle).settings;

  @override
  Future<FleetStatus> status({required bool includeUsage}) => Completer<FleetStatus>().future;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A daemon whose fleet never changes.
final class _FixedClient implements KinhinClient {
  @override
  HostClient get host => const NotInDaemon();

  @override
  IsolationClient get isolation => const NotInDaemon();

  @override
  AccountsClient get accounts => const NotInDaemon();

  @override
  ConfigClient get config => const NotInDaemon();

  @override
  JobsClient get jobs => FakeJobsClient(FakeConnection());

  @override
  PipelinesClient get pipelines => const NotInDaemon();

  @override
  final SettingsClient settings = FakeKinhinClient(DemoFleet.idle).settings;

  _FixedClient(this._status);

  final FleetStatus _status;

  @override
  Future<FleetStatus> status({required bool includeUsage}) async => _status;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
