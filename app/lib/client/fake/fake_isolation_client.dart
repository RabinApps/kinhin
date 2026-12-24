import '../../rpc/rpc_failure.dart';
import '../../schema/sandbox_status.dart';
import '../isolation_client.dart';
import 'fake_connection.dart';

/// The Isolation page, in memory.
final class FakeIsolationClient implements IsolationClient {
  /// Creates it on [connection].
  FakeIsolationClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  /// Whether the daemon has no answer about the sandbox, like the Rust one.
  bool isUnknown = false;

  /// Whether Node, ripgrep and `srt` are there.
  bool engineInstalled = true;

  /// The sandbox users; null on a machine that is not a Mac.
  SandboxUsers? users = const SandboxUsers(
    installed: true,
    ok: true,
    users: [
      SandboxUser(name: '_kinhinsb1', uid: 450, busy: false),
      SandboxUser(name: '_kinhinsb2', uid: 451, busy: true),
    ],
  );

  /// Whether gVisor is there.
  bool? gvisorInstalled = false;

  /// The accounts that `strict` cannot serve.
  List<String> refusedAccounts = const [];

  /// Whether tasks may run in the sandbox as the user themselves.
  bool ownUserAllowed = false;

  /// Whether the administrator says no when asked.
  bool administratorRefuses = false;

  @override
  Future<SandboxStatus> sandbox() async {
    connection.check();
    if (isUnknown) throw const DaemonTooOld();
    return SandboxStatus(
      engine: engineInstalled
          ? const [
              EngineCheck(name: 'srt', ok: true, detail: '0.0.83'),
              EngineCheck(name: 'Node.js', ok: true, detail: '22.14', minimum: '22.12'),
              EngineCheck(name: 'ripgrep', ok: true, detail: '14.1'),
            ]
          : const [
              EngineCheck(name: 'srt', ok: false, detail: 'not installed'),
              EngineCheck(name: 'Node.js', ok: false, detail: '18.19 is older than 22.12', minimum: '22.12'),
              EngineCheck(name: 'ripgrep', ok: true, detail: '14.1'),
            ],
      engineInstallCommand: 'brew install node ripgrep && npm install -g @anthropic-ai/sandbox-runtime@0.0.83',
      profiles: const [
        SandboxProfile(name: 'generic', writable: _writable, unreadable: _unreadable),
        SandboxProfile(name: 'node', writable: _writable, unreadable: _unreadable, hosts: ['registry.npmjs.org']),
        SandboxProfile(
          name: 'xcode',
          writable: [..._writable, '<run>/derived-data', '/var/folders'],
          unreadable: _unreadable,
          opensSharedTemp: true,
        ),
      ],
      users: users,
      ownUserAllowed: ownUserAllowed,
      gvisorInstalled: gvisorInstalled,
      refusedAccounts: refusedAccounts,
    );
  }

  static const _writable = ['<run>/work', '<run>/home', '<run>/tmp'];
  static const _unreadable = ['/Users', '/Volumes', '/private/tmp', '/private/var/tmp', '/private/var/folders'];

  @override
  Future<void> allowOwnUser({required bool allowed}) async {
    connection.check();
    if (administratorRefuses) throw const DaemonRefused('cancelled');
    ownUserAllowed = allowed;
  }
}
