import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_host_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_app/schema/host_info.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/recorded_daemon.dart';

void main() {
  test('a system and a runtime that the app does not know do no harm', () async {
    final daemon = RecordedDaemon('ready');
    daemon.payload('host_info')
      ..['system'] = 'freebsd'
      ..['runtimes'] = ['docker', 'jails'];
    final info = await RpcHostClient(daemon).info();
    expect((info.system, info.system.isKnown), (const HostSystem('freebsd'), false));
    expect(info.runtimes, [RuntimeId.docker]);
    expect(daemon.calls, [('host_info', null)]);
  });

  test('only a machine without a config or accounts has to be set up', () async {
    for (final (reason, complete) in [
      ('config_missing', false),
      ('no_accounts', false),
      ('config_invalid', true),
      ('unsupported', true),
      ('no_token', true),
      ('other', true),
      ('a_new_one', true),
      (null, true),
    ]) {
      final daemon = RecordedDaemon('no_config');
      final answer = daemon.payload('host_info')..remove('setupProblem');
      if (reason != null) answer['setupProblem'] = reason;
      final info = await RpcHostClient(daemon).info();
      expect((info.setupComplete, info.setupProblem?.raw), (complete, reason), reason: reason);
      expect(daemon.calls, hasLength(1), reason: 'the daemon says it all in one answer');
    }
  });

  test('without an answer there is no machine', () {
    expect(RpcHostClient(RecordedDaemon.of({})).info(), throwsA(isA<DaemonTooOld>()));
    final unreadable = RecordedDaemon('ready')..payload('host_info').remove('system');
    expect(RpcHostClient(unreadable).info(), throwsA(isA<UnreadableAnswer>()));
  });
}
