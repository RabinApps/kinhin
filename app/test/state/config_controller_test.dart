import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/state/config_controller.dart';
import 'package:kinhin_app/state/fleet_controller.dart';

void main() {
  test('an edit is for the file the user saw', () async {
    final client = FakeConfigClient(FakeConnection());
    final config = ConfigController(client);
    await config.refresh();
    await config.edit(const [
      SetValues({'max_runners': 9}),
    ]);
    expect(config.value!.config!.maxRunners, 9);

    client.settings = {'max_runners': 2};
    await expectLater(
      config.edit(const [
        SetValues({'max_runners': 4}),
      ]),
      throwsA(isA<ConfigChanged>()),
    );
    expect(config.value!.config!.maxRunners, 2, reason: 'it was read again');
    await config.edit(const [
      SetValues({'max_runners': 4}),
    ]);
    expect(config.value!.config!.maxRunners, 4);

    expect((await config.validate('{'))!.valid, isFalse);
    await config.replace(config.value!.revision, '{"max_runners": 1}');
    expect(config.value!.config!.maxRunners, 1);
    config.dispose();
  });

  test('a text with something hidden goes back with its mask, and is not checked before', () async {
    final client = FakeConfigClient(FakeConnection())..masked = true;
    final config = ConfigController(client);
    addTearDown(config.dispose);
    await config.refresh();
    expect((config.value!.editable, config.answersInPart), (true, false));
    const text = '{"max_runners": 1, "base_image": "[REDACTED]"}';
    expect(await config.validate(text), isNull, reason: 'it is not the text of the file');
    await config.replace(config.value!.revision, text);
    expect(client.replacements, [text]);
  });

  test('a file that is saved but not used says so until the next one that is', () async {
    final client = FakeConfigClient(FakeConnection());
    final fleet = FleetController(FakeKinhinClient(DemoFleet.running));
    final config = ConfigController(client, [fleet]);
    addTearDown(config.dispose);
    addTearDown(fleet.dispose);
    await config.refresh();
    client.reloadProblem = 'reload failed: no token';
    await config.edit(const [
      SetValues({'max_runners': 9}),
    ]);
    expect(config.value!.config!.maxRunners, 9, reason: 'it was saved');
    expect((config.reloadProblem, config.notInUse), ('reload failed: no token', 'reload failed: no token'));
    await pumpEventQueue();
    expect(fleet.value, isNotNull, reason: 'the fleet may be another one now');

    client.reloadProblem = null;
    await config.edit(const [
      SetValues({'max_runners': 9}),
    ]);
    expect(config.reloadProblem, isNotNull, reason: 'nothing was written, so nothing was tried');
    client.check = (_) => 'no';
    await expectLater(
      config.edit(const [
        SetValues({'max_runners': 8}),
      ]),
      throwsA(isA<DaemonRefused>()),
    );
    expect(config.reloadProblem, isNotNull);
    client.problem = 'line 3';
    await config.refresh();
    expect(config.notInUse, 'line 3', reason: 'what is wrong with the file now comes first');
    client
      ..problem = null
      ..check = (_) => null;
    await config.refresh();
    await config.edit(const [
      SetValues({'max_runners': 8}),
    ]);
    expect(config.notInUse, isNull);
  });

  test('a fleet that begins again uses the file as it is', () async {
    final client = FakeConfigClient(FakeConnection())..reloadProblem = 'no';
    final config = ConfigController(client);
    addTearDown(config.dispose);
    await config.refresh();
    await config.edit(const [
      SetValues({'max_runners': 9}),
    ]);
    var told = 0;
    config
      ..addListener(() => told++)
      ..fleetBeganAgain()
      ..fleetBeganAgain();
    expect((config.reloadProblem, told), (null, 1));
  });

  test('a daemon that gives only the text answers in part', () async {
    final client = FakeConfigClient(FakeConnection())..textOnly = true;
    final config = ConfigController(client);
    addTearDown(config.dispose);
    expect(config.answersInPart, isFalse, reason: 'nothing is known yet');
    await config.refresh();
    expect((config.answersInPart, config.value!.editable, config.failure), (true, false, null));
    await expectLater(config.replace(config.value!.revision, '{}'), throwsA(isA<DaemonTooOld>()));
    expect(client.replacements, isEmpty);
    client.problem = 'line 3';
    await config.refresh();
    expect((config.answersInPart, config.value!.editable), (false, false), reason: 'nobody could say more');
  });
}
