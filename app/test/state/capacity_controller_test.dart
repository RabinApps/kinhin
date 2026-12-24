import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_host_client.dart';
import 'package:kinhin_app/models/runtimes/capacity_draft.dart';
import 'package:kinhin_app/models/runtimes/idle_floors.dart';
import 'package:kinhin_app/models/runtimes/strict_sharing.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_app/state/capacity_controller.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/host_controller.dart';

void main() {
  late FakeConnection connection;
  late FakeConfigClient client;
  late FakeHostClient machine;
  late HostController host;
  late ConfigController config;
  late CapacityController capacity;

  setUp(() async {
    client = FakeConfigClient(connection = FakeConnection());
    machine = FakeHostClient(connection);
    host = HostController(machine);
    config = ConfigController(client);
    capacity = CapacityController(config, host);
    await config.refresh();
  });

  tearDown(() {
    capacity.dispose();
    config.dispose();
    host.dispose();
  });

  test('knows nothing before the file does', () {
    final early = ConfigController(client);
    final capacity = CapacityController(early, host);
    expect(
      (capacity.canEdit, capacity.number(CapacityField.vmMemory), capacity.flag(CapacitySwitch.ephemeral)),
      (
        false, 8, true, //
      ),
    );
    capacity.dispose();
    early.dispose();
  });

  test('changes wait, count, and are written together', () async {
    capacity
      ..set(CapacityField.maxRunners, 8)
      ..set(CapacityField.namedImageWarmPool, 1, image: 'xcode')
      ..setSwitch(CapacitySwitch.autoResume, on: false);
    expect((capacity.pendingCount, capacity.canApply, capacity.applied), (3, true, false));
    expect((await client.read()).config!.maxRunners, 6);
    await capacity.apply();
    expect((capacity.pendingCount, capacity.applied, capacity.number(CapacityField.maxRunners)), (0, true, 8));
    expect((await client.read()).config!.images!.single.warmPool, 1);
    capacity.set(CapacityField.maxRunners, 9);
    expect(capacity.applied, isFalse);
    capacity.revert();
    expect((capacity.hasPending, capacity.number(CapacityField.maxRunners)), (false, 8));
  });

  test('a change that goes back is no change', () {
    capacity
      ..set(CapacityField.maxRunners, 8)
      ..set(CapacityField.maxRunners, 6);
    expect(capacity.hasPending, isFalse);
  });

  test('changes outlive a file that changes, or that does not load for a while', () async {
    capacity.set(CapacityField.maxRunners, 8);
    client.settings = {'max_runners': 3, 'min_runners': 2};
    await config.refresh();
    expect((capacity.number(CapacityField.maxRunners), capacity.number(CapacityField.minRunners)), (8, 2));
    client.problem = 'bad';
    await config.refresh();
    expect((capacity.canEdit, capacity.hasPending), (false, false));
    client.problem = null;
    await config.refresh();
    expect(capacity.number(CapacityField.maxRunners), 8);
  });

  test('a rule that is broken holds Apply back', () async {
    capacity.set(CapacityField.dockerMinIdle, 5);
    final issue = capacity.issueOf(const {IdleFloor.docker})!;
    expect((issue.limit, issue.allowed, capacity.canApply), (IdleLimit.dockerSlots, 3, false));
    await capacity.apply();
    expect((await client.read()).config!.docker!.minIdle, 2);
    capacity.set(CapacityField.dockerMinIdle, 3);
    expect(capacity.canApply, isTrue);
  });

  test('a refusal keeps the changes', () async {
    client.check = (_) => 'no';
    capacity.set(CapacityField.maxRunners, 8);
    await capacity.apply();
    expect(capacity.failure, isA<DaemonRefused>());
    expect(capacity.pendingCount, 1);
    capacity.set(CapacityField.maxRunners, 7);
    expect(capacity.failure, isNull);
    connection.failure = const DaemonNotRunning();
    await config.refresh();
    expect(capacity.canApply, isFalse);
  });

  test('several jobs per VM say what strict isolation makes of them', () {
    expect(capacity.sharing, isNull);
    capacity.set(CapacityField.runnersPerVm, 2);
    expect(capacity.sharing, isNotNull);
  });

  test('a machine without Tart has no macOS VMs to share or to keep idle', () async {
    client.settings = {'runners_per_vm': 2, 'image_min_idle': 3};
    await config.refresh();
    expect(capacity.sharing, isA<SharesMacOsVms>());
    machine.system = HostSystem.linux;
    await host.refresh();
    expect(capacity.sharing, isA<NoMacOsVm>());
    capacity.set(CapacityField.maxRunners, 1);
    expect(capacity.issues, isEmpty);
  });

  test('an Apply that ends after the app tells nobody', () async {
    final config = ConfigController(client);
    await config.refresh();
    final capacity = CapacityController(config, host)..set(CapacityField.maxRunners, 8);
    final applying = capacity.apply();
    capacity.dispose();
    await applying;
    config.dispose();
  });
}
