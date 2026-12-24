import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/demo_config.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_host_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/host_controller.dart';
import 'package:kinhin_app/state/split_controller.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  late FakeConnection connection;
  late FakeConfigClient client;
  late ConfigController config;
  late HostController host;
  late SplitController split;
  const tart = RuntimeId.tart;
  const container = RuntimeId.appleContainer;
  const docker = RuntimeId.docker;

  setUp(() async {
    connection = FakeConnection();
    client = FakeConfigClient(connection);
    config = ConfigController(client);
    host = HostController(FakeHostClient(connection));
    split = SplitController(config, host);
    expect((split.budget, split.caps, split.canMove(tart)), (null, null, false));
    await config.refresh();
    await host.refresh();
  });

  tearDown(() {
    split.dispose();
    config.dispose();
    host.dispose();
  });

  Future<Map<String, double>> written() async => (await client.read()).config!.runtimes!.budget!;

  test('a drag shows at once and is written on release', () async {
    split
      ..startDrag()
      ..drag(docker, 0.35)
      ..drag(docker, 0.4);
    expect(split.budget![docker], 0.4);
    expect((await written())['docker'], 0.2);
    split.endDrag();
    await pumpEventQueue();
    final now = await written();
    expect(now['docker'], 0.4);
    expect(now.values.reduce((a, b) => a + b), closeTo(1, 1e-9));
    expect(split.budget!.written, now);
  });

  test('a drag back to the start writes nothing', () async {
    split
      ..startDrag()
      ..drag(docker, 0.2)
      ..endDrag();
    await pumpEventQueue();
    expect(config.value!.revision, '1');
  });

  test('only the newest split is written after one that is under way', () async {
    split
      ..type(docker, '30')
      ..type(docker, '35')
      ..type(docker, '40');
    await pumpEventQueue();
    expect(((await written())['docker'], config.value!.revision), (0.4, '3'));
  });

  test('a typed share is held back by the locks, and says so', () async {
    split
      ..toggleLock(tart)
      ..type(docker, '90');
    expect((split.isLocked(tart), split.budget![docker], split.budget![tart]), (true, 0.5, 0.5));
    expect(split.capped!.limit, 0.5);
    expect(split.capped!.locked, [tart]);
    split.toggleLock(tart);
    expect((split.isLocked(tart), split.capped), (false, null));
    await pumpEventQueue();
  });

  test('what is no number, or is locked, changes nothing', () {
    split
      ..type(docker, 'many')
      ..toggleLock(docker)
      ..type(docker, '90');
    expect(split.budget![docker], 0.2);
  });

  test('a refusal puts the split back', () async {
    client.check = (_) => 'no';
    split.type(docker, '40');
    await pumpEventQueue();
    expect(split.failure, isA<DaemonRefused>());
    expect(split.budget![docker], 0.2);
  });

  test('a runtime that goes away loses its lock, and the drag it was in', () async {
    split
      ..toggleLock(docker)
      ..startDrag()
      ..drag(container, 0.4);
    client.settings = demoConfig()..remove('docker');
    await config.refresh();
    expect(split.isLocked(docker), isFalse);
    expect(split.budget!.pools, [tart, container]);
    split
      ..drag(container, 0.1)
      ..endDrag();
    await pumpEventQueue();
    expect(await written(), {'tart': 0.9, 'appleContainer': 0.1});
  });

  test('there are caps only for a machine that is split', () async {
    expect(split.caps!.keys, {tart, container, docker});
    await config.edit(const [
      SetValues({'runtimes.budget': null}),
    ]);
    expect(split.caps, isNull);
    split
      ..startDrag()
      ..drag(docker, 0.3);
    expect(split.caps![docker], 1);
  });

  test('a split that is written after the app tells nobody', () async {
    final split = SplitController(config, host)..type(docker, '40');
    split.dispose();
    await pumpEventQueue();
    expect((await written())['docker'], 0.4);
  });
}
