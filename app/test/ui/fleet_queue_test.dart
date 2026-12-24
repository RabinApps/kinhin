import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/accounts_client.dart';
import 'package:kinhin_app/client/config_client.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/client/host_client.dart';
import 'package:kinhin_app/client/isolation_client.dart';
import 'package:kinhin_app/client/jobs_client.dart';
import 'package:kinhin_app/client/kinhin_client.dart';
import 'package:kinhin_app/client/pipelines_client.dart';
import 'package:kinhin_app/client/settings_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/schema/settings.dart';
import 'package:kinhin_app/ui/components/basics.dart';
import 'package:kinhin_app/ui/pages/fleet/queue_card.dart';
import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_driver.dart';

Finder _button(String label) => find.widgetWithText(AppButton, label);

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

/// The names of the waiting jobs from top to bottom.
List<String> _order(WidgetTester tester) {
  final names = ['e2e', 'build', 'test', 'deploy'];
  double top(String name) =>
      tester.getTopLeft(find.descendant(of: find.byType(QueuedWorkCard), matching: find.text(name))).dy;
  return names..sort((a, b) => top(a).compareTo(top(b)));
}

void main() {
  late FakeKinhinClient client;
  setUp(() => client = FakeKinhinClient(DemoFleet.running));

  /// Tall enough for the whole page.
  Future<void> open(WidgetTester tester, {bool pinned = true}) async {
    if (pinned) await client.pinQueuedJob('job-3');
    await openApp(tester, client, size: const Size(1000, 2200));
  }

  Future<void> dragOnto(WidgetTester tester, String job, String target) async {
    final handle = find.descendant(
      of: find.ancestor(of: find.text(job), matching: find.byType(RowBox)),
      matching: find.byWidgetPredicate((widget) => widget is Draggable),
    );
    final drag = await tester.startGesture(tester.getCenter(handle), kind: PointerDeviceKind.mouse);
    await tester.pump();
    await drag.moveBy(const Offset(0, 10));
    await drag.moveTo(tester.getCenter(find.ancestor(of: find.text(target), matching: find.byType(RowBox))));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
  }

  testWidgets('one pinned job has no order to change', (tester) async {
    await open(tester, pinned: false);
    expect(find.byTooltip('Move e2e'), findsNothing);
    expect(find.textContaining('Pinned jobs get priority'), findsOneWidget);
  });

  testWidgets('a job takes the place of the pinned one it is dropped on', (tester) async {
    await open(tester);
    expect(find.textContaining('Drag pinned jobs'), findsOneWidget);
    expect(_order(tester), ['e2e', 'test', 'build', 'deploy']);
    expect(
      [
        for (final place in const ['▲1', '▲2', '#1', '#2']) find.text(place).evaluate().length,
      ],
      [1, 1, 1, 1],
    );
    await dragOnto(tester, 'test', 'e2e');
    expect(_order(tester), ['test', 'e2e', 'build', 'deploy']);
    await dragOnto(tester, 'deploy', 'test');
    expect(_order(tester), ['deploy', 'test', 'e2e', 'build']);
    expect(find.text('Next'), findsNWidgets(3));
    await dragOnto(tester, 'deploy', 'deploy');
    expect(_order(tester).first, 'deploy');
  });

  testWidgets('the menu of a pinned job moves it too', (tester) async {
    await open(tester);
    await _tap(tester, find.byTooltip('Move e2e'));
    expect(tester.widget<MenuItemButton>(find.widgetWithText(MenuItemButton, 'Move up')).onPressed, isNull);
    await tester.tap(find.text('Move down'));
    await tester.pumpAndSettle();
    expect(_order(tester), ['test', 'e2e', 'build', 'deploy']);
    client.connection.failure = const DaemonRefused('gone');
    await _tap(tester, find.byTooltip('Move e2e'));
    await tester.tap(find.text('Move up'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't pin e2e"), findsOneWidget);
  });

  testWidgets('starts or cancels the waiting jobs of an account', (tester) async {
    await open(tester, pinned: false);
    await _tap(tester, _buttonIn('github', 'Requeue'));
    expect(find.text('Oldest first · 1 pinned · 4 queued'), findsOneWidget);
    await _tap(tester, _buttonIn('gitlab', 'Requeue'));
    expect(find.text("Couldn't requeue the queued jobs"), findsOneWidget);
    await _tap(tester, _button('OK'));
    await _tap(tester, _buttonIn('gitlab', 'Skip'));
    expect(find.text("Couldn't skip the queued jobs"), findsOneWidget);
    await _tap(tester, _button('OK'));
    await _tap(tester, _buttonIn('github', 'Skip'));
    expect(find.text('Oldest first · 1 pinned · 4 queued'), findsNothing);
  });

  testWidgets('a fleet that serves nobody says so', (tester) async {
    client = FakeKinhinClient(DemoFleet.idle)..forges = const [];
    await open(tester, pinned: false);
    expect(find.text('No forges attached — queue will always be empty.'), findsOneWidget);
  });

  testWidgets('says that the settings could not be applied', (tester) async {
    client.config.problem = 'max_runners must be ≥ min_runners';
    await open(tester, pinned: false);
    expect(find.textContaining("couldn't be applied: max_runners must be ≥ min_runners."), findsOneWidget);
  });

  testWidgets('says that the daemon belongs to another version', (tester) async {
    client.settings.mismatch = const DaemonMismatch(daemonVersion: '1.8.0', appVersion: '1.9.0');
    await open(tester, pinned: false);
    expect(find.textContaining('The background daemon runs 1.8.0, this app is 1.9.0.'), findsOneWidget);
    expect(find.textContaining('kinhin daemon install'), findsOneWidget);
  });

  testWidgets('warns of jobs on the machine itself', (tester) async {
    for (final (system, place) in const [(HostSystem.macos, 'this Mac'), (HostSystem.linux, 'this machine')]) {
      await openApp(tester, _HostFleet(system), size: const Size(1000, 1500));
      expect(find.text('These run unisolated on $place. Open Isolation for details.'), findsOneWidget);
      expect(find.text('1 instance · unisolated'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

/// A fleet with one instance, on the machine itself.
final class _HostFleet implements KinhinClient {
  _HostFleet(HostSystem system) {
    _fleet.host.system = system;
  }

  final _fleet = FakeKinhinClient(DemoFleet.idle);

  @override
  HostClient get host => _fleet.host;

  @override
  IsolationClient get isolation => _fleet.isolation;

  @override
  AccountsClient get accounts => _fleet.accounts;

  @override
  ConfigClient get config => _fleet.config;

  @override
  JobsClient get jobs => _fleet.jobs;

  @override
  PipelinesClient get pipelines => _fleet.pipelines;

  @override
  SettingsClient get settings => _fleet.settings;

  @override
  Future<FleetStatus> status({required bool includeUsage}) async => const FleetStatus(
    capacityCap: 1,
    desired: 1,
    jobCapacity: 1,
    paused: false,
    queueDepth: 0,
    running: true,
    updatedAt: ReferenceDate(0),
    records: [
      VmRecord(
        id: 'host-a1',
        runtime: 'host',
        phase: VmPhase.warm,
        createdAt: ReferenceDate(0),
        updatedAt: ReferenceDate(0),
      ),
    ],
  );

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
