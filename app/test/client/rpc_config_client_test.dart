import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_config_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_app/state/config_controller.dart';

import '../support/recorded_daemon.dart';

void main() {
  test('a text is checked without saving it', () async {
    final daemon = RecordedDaemon('no_accounts');
    final found = await RpcConfigClient(daemon).validate('accounts: []');
    expect(found.valid, isFalse);
    expect(found.error, contains('has no accounts yet'));
    expect(daemon.calls.single.$1, 'config_validate');
    expect(daemon.calls.single.$2, {'text': 'accounts: []'});
  });

  test('nothing is sent to change the file, least of all a text with a mask', () async {
    for (final name in ['ready', 'webhook']) {
      final daemon = RecordedDaemon(name);
      final config = ConfigController(RpcConfigClient(daemon));
      addTearDown(config.dispose);
      await config.refresh();
      final file = config.value!;
      expect(file.replaceable, isFalse);
      await expectLater(config.replace(file.revision, '${file.text}\n'), throwsA(isA<DaemonTooOld>()));
      await expectLater(RpcConfigClient(daemon).replace(file.revision, file.text), throwsA(isA<DaemonTooOld>()));
      await expectLater(
        config.edit(const [
          RemoveValue(['isolation']),
        ]),
        throwsA(isA<DaemonTooOld>()),
      );
      expect({for (final (method, payload) in daemon.calls) (method, payload)}, {('config_get', null)});
    }
  });

  test('an answer that cannot be read says so', () {
    final daemon = RecordedDaemon('ready')..payload('config_get').remove('revision');
    expect(RpcConfigClient(daemon).read(), throwsA(isA<UnreadableAnswer>()));
  });
}
