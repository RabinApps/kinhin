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

    expect(await config.validate('{'), isNotNull);
    await config.replace(config.value!.revision, '{"max_runners": 1}');
    expect(config.value!.config!.maxRunners, 1);
    config.dispose();
  });
}
