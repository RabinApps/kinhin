import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_isolation_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';

import '../support/recorded_daemon.dart';

/// A daemon that can do [methods].
RecordedDaemon _daemon(List<String>? methods, {Object? answer}) => RecordedDaemon.of({
  'ping': {
    'payload': {'pong': true, 'capabilities': ?methods},
  },
  'isolation_status': ?answer,
  'allow_own_user_sandbox': <String, Object?>{},
});

void main() {
  test('the Rust daemon says what is missing on Linux, and has nothing that only a Mac has', () async {
    final status = await RpcIsolationClient(RecordedDaemon('ready')).sandbox();
    expect(
      {for (final check in status.engine!) check.name: check.ok},
      {'node': true, 'ripgrep': true, 'srt': false, 'bubblewrap': false, 'socat': false},
    );
    expect(status.engineInstallCommand, contains('bubblewrap socat'));
    expect(status.profiles!.map((profile) => profile.name), ['generic', 'node']);
    expect((status.ownUserAllowed, status.canAllowOwnUser, status.users), (true, false, null));
    expect(status.gvisorInstalled, isFalse);
    expect(status.refusedAccounts, isEmpty);
  });

  test('the Rust daemon tries the sandbox itself, once everything is there', () async {
    final engine = (await RpcIsolationClient(RecordedDaemon('sandbox_ready')).sandbox()).engine!;
    expect(engine.map((check) => check.name), containsAll(['bubblewrap', 'socat', 'srt', 'self-check']));
    expect(engine.every((check) => check.ok), isTrue);
  });

  test('it names the accounts that strict cannot serve', () async {
    expect((await RpcIsolationClient(RecordedDaemon('strict')).sandbox()).refusedAccounts, ['gitea']);
  });

  test('a daemon that does not name the method is too old, and is not asked', () async {
    for (final methods in [
      null,
      <String>[],
      ['status'],
    ]) {
      final daemon = _daemon(methods);
      await expectLater(RpcIsolationClient(daemon).sandbox(), throwsA(isA<DaemonTooOld>()), reason: '$methods');
      expect(daemon.calls.map((call) => call.$1), ['ping']);
    }
  });

  test('an answer without a part that has to be there is no answer', () {
    final daemon = _daemon(const ['isolation_status'], answer: {'payload': <String, Object?>{}});
    expect(RpcIsolationClient(daemon).sandbox(), throwsA(isA<UnreadableAnswer>()));
  });

  test('only a daemon that names it can change who may run in the sandbox', () async {
    final daemon = _daemon(const [
      'isolation_status',
      'allow_own_user_sandbox',
    ], answer: RecordedDaemon('ready').answers['isolation_status']);
    final client = RpcIsolationClient(daemon);
    expect((await client.sandbox()).canAllowOwnUser, isTrue);
    await client.allowOwnUser(allowed: true);
    expect(daemon.calls.last.$1, 'allow_own_user_sandbox');
    expect(daemon.calls.last.$2, {'allowed': true});
    expect(daemon.lastDeadline, greaterThan(const Duration(minutes: 5)), reason: 'macOS waits that long');
  });
}
