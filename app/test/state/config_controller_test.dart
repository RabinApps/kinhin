import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/state/config_controller.dart';

void main() {
  test('an edit is for the file the user saw', () async {
    final client = FakeConfigClient(FakeConnection());
    final config = ConfigController(client);
    await config.refresh();
    await config.edit(const [
      SetValue(['max_runners'], 9),
    ]);
    expect(config.value!.config!.maxRunners, 9);

    client.settings = {'max_runners': 2};
    await expectLater(
      config.edit(const [
        SetValue(['max_runners'], 4),
      ]),
      throwsA(isA<ConfigChanged>()),
    );
    expect(config.value!.config!.maxRunners, 2, reason: 'it was read again');
    await config.edit(const [
      SetValue(['max_runners'], 4),
    ]);
    expect(config.value!.config!.maxRunners, 4);

    expect((await config.validate('{')).valid, isFalse);
    await config.replace(config.value!.revision, '{"max_runners": 1}');
    expect(config.value!.config!.maxRunners, 1);
    config.dispose();
  });

  test('a text with something hidden never becomes the file', () async {
    final client = FakeConfigClient(FakeConnection())..masked = true;
    final config = ConfigController(client);
    addTearDown(config.dispose);
    await config.refresh();
    expect((config.value!.replaceable, config.answersInPart), (false, false));
    await expectLater(config.replace(config.value!.revision, '{"max_runners": 1}'), throwsA(isA<DaemonTooOld>()));
    expect(client.replacements, isEmpty);
    // An edit names what it changes, so what is hidden stays.
    await config.edit(const [
      SetValue(['max_runners'], 4),
    ]);
    expect(config.value!.config!.maxRunners, 4);
  });

  test('a daemon that gives only the text answers in part', () async {
    final client = FakeConfigClient(FakeConnection())..textOnly = true;
    final config = ConfigController(client);
    addTearDown(config.dispose);
    expect(config.answersInPart, isFalse, reason: 'nothing is known yet');
    await config.refresh();
    expect((config.answersInPart, config.value!.replaceable, config.failure), (true, false, null));
    client.problem = 'line 3';
    await config.refresh();
    expect((config.answersInPart, config.value!.replaceable), (false, false), reason: 'nobody could say more');
  });
}
