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
    expect(daemon.calls, [('host_info', null)], reason: 'setup is complete, so nothing else is asked');
  });

  test('a daemon that cannot check a config is taken at its word', () async {
    final daemon = RecordedDaemon('broken_config')..answers.remove('config_validate');
    expect((await RpcHostClient(daemon).info()).setupComplete, isFalse);
  });

  test('without an answer there is no machine', () {
    expect(RpcHostClient(RecordedDaemon.of({})).info(), throwsA(isA<DaemonTooOld>()));
    final unreadable = RecordedDaemon('ready')..payload('host_info').remove('system');
    expect(RpcHostClient(unreadable).info(), throwsA(isA<UnreadableAnswer>()));
    final busy = RecordedDaemon('no_config')..answers['config_validate'] = {'error': 'busy'};
    expect(RpcHostClient(busy).info(), throwsA(isA<DaemonRefused>()));
  });
}
