import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/models/setup_plan.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/accounts.dart';
import 'package:kinhin_app/state/accounts_controller.dart';
import 'package:kinhin_app/state/accounts_form.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/host_controller.dart';
import 'package:kinhin_app/state/jobs_controller.dart';
import 'package:kinhin_app/state/setup_controller.dart';
import 'package:kinhin_app/state/setup_form.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

final class _Setup {
  final client = FakeKinhinClient(DemoFleet.setup);
  late final host = HostController(client.host);
  late final config = ConfigController(client.config);
  late final accounts = AccountsController(client.accounts);
  late final setup = SetupController(client.accounts);
  late final jobs = JobsController(client.jobs, interval: Duration.zero);
  late final accountsForm = AccountsForm(accounts, config);
  late final form = SetupForm(accountsForm, host, config, setup, jobs);

  Future<void> open() async {
    form;
    addTearDown(() {
      form.dispose();
      for (final it in [accountsForm, host, config, accounts, setup, jobs]) {
        it.dispose();
      }
    });
    await Future.wait([host.refresh(), config.refresh(), accounts.refresh(), setup.refresh()]);
  }
}

void main() {
  test('the plan waits for the daemon', () async {
    final it = _Setup();
    expect(it.form.plan, isNull);
    await it.open();
    expect(it.form.plan!.blockers(SetupStep.review), SetupBlocker.values);
  });

  test('switches the only runtime on once, and then leaves the choice to the user', () async {
    final it = _Setup();
    it.client.accounts.tools[RuntimeId.docker] = ToolState.installed;
    await it.open();
    it.form.show(SetupStep.machine);
    await pumpEventQueue();
    expect(it.form.switchedOn, LinuxChoice.docker);
    expect(it.form.plan!.activeContainers, [RuntimeId.docker]);

    await it.form.turn(LinuxChoice.docker, on: false);
    it.form
      ..show(SetupStep.connect)
      ..show(SetupStep.machine);
    await pumpEventQueue();
    expect([it.form.switchedOn, it.form.plan!.activeContainers], [null, isEmpty]);
  });

  test('a switch that is not saved says why', () async {
    final it = _Setup();
    await it.open();
    it.client.connection.failOnce = const DaemonRefused('busy');
    await it.form.use(LinuxChoice.docker);
    expect([it.form.failure, it.form.installing], [isA<DaemonRefused>(), null]);
    await it.form.use(LinuxChoice.docker);
    expect([it.form.failure, it.form.installing], [null, RuntimeId.docker], reason: 'then it asks how to install it');
  });

  test('starts the service of a runtime that has one', () async {
    final it = _Setup();
    it.client.accounts.tools[RuntimeId.appleContainer] = ToolState.stopped;
    await it.open();
    await it.form.use(LinuxChoice.appleContainer);
    expect(it.client.jobs.requests.single.arguments, {'runtime': 'appleContainer', 'method': 'start-service'});
    expect([it.form.isWorking, it.form.workedOn], [true, RuntimeId.appleContainer]);
    await pumpEventQueue(times: 100);
    expect(it.form.isWorking, isFalse);
    expect(it.form.plan!.tool(RuntimeId.appleContainer)!.state, ToolState.installed, reason: 'it looked again');
  });

  test('the fleet can start while the image is prepared', () async {
    final it = _Setup();
    it.client.accounts.tools[RuntimeId.tart] = ToolState.installed;
    await it.open();
    await it.form.turn(LinuxChoice.tart, on: true);
    expect(it.form.imageIsOutdated, isTrue);
    await it.form.buildImage(RuntimeId.tart);
    expect([it.form.imageIsOutdated, it.form.plan!.buildingImage], [false, true]);
    expect(it.form.plan!.blockers(SetupStep.machine), isEmpty);
    await pumpEventQueue(times: 100);
    expect([it.form.plan!.buildingImage, it.form.plan!.tartReady], [false, true]);
  });

  test('the share and the start at login are in the file', () async {
    final it = _Setup();
    it.client.accounts.tools
      ..[RuntimeId.tart] = ToolState.installed
      ..[RuntimeId.docker] = ToolState.installed;
    await it.open();
    await it.form.turn(LinuxChoice.docker, on: true);
    await it.form.share(RuntimeId.docker, 25);
    expect(it.form.plan!.shares, {RuntimeId.tart: 75, RuntimeId.docker: 25});
    it.form.autostart = false;
    await it.form.finish();
    expect(it.config.value!.config!.autostart?.value, false);
    expect(it.client.host.setupComplete, isTrue);
  });
}
