import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/sandbox_status.dart';
import '../isolation_client.dart';
import 'fake_connection.dart';

/// The Isolation page, in memory. It is a Mac with everything, until [becomeLinux].
final class FakeIsolationClient implements IsolationClient {
  /// Creates it on [connection].
  FakeIsolationClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  /// Whether the daemon has no answer about the sandbox, like the Swift one.
  bool isUnknown = false;

  /// What the sandbox is built with.
  List<IsolationEngineCheck> engine = const [
    IsolationEngineCheck(name: 'srt', ok: true, detail: '0.0.83'),
    IsolationEngineCheck(name: 'Node.js', ok: true, detail: '22.14', minimum: '22.12'),
    IsolationEngineCheck(name: 'ripgrep', ok: true, detail: '14.1'),
  ];

  /// The command that installs what is missing.
  String? engineInstallCommand;

  /// The profiles a task can choose from.
  List<IsolationProfile> profiles = const [
    IsolationProfile(name: 'generic', writable: _writable, unreadable: _onMac, hosts: [], opensSharedTemp: false),
    IsolationProfile(
      name: 'node',
      writable: _writable,
      unreadable: _onMac,
      hosts: ['registry.npmjs.org'],
      opensSharedTemp: false,
    ),
    IsolationProfile(
      name: 'xcode',
      writable: [..._writable, '<run>/derived-data', '/var/folders'],
      unreadable: _onMac,
      hosts: [],
      opensSharedTemp: true,
    ),
  ];

  /// The sandbox users; null where the daemon says nothing about them.
  IsolationUsers? users = sandboxUsers(
    users: const [
      IsolationUser(name: '_kinhinsb1', uid: 450, busy: false),
      IsolationUser(name: '_kinhinsb2', uid: 451, busy: true),
    ],
  );

  /// Whether gVisor is there.
  bool? gvisorInstalled = false;

  /// The accounts that `strict` cannot serve.
  List<String> refusedAccounts = const [];

  /// Why; null for a daemon that does not say.
  List<IsolationRefusedAccount>? accountRefusals;

  /// Whether tasks may run in the sandbox as the user themselves.
  bool ownUserAllowed = false;

  /// Whether the daemon can change [ownUserAllowed].
  bool canAllowOwnUser = true;

  /// Whether the administrator says no when asked.
  bool administratorRefuses = false;

  /// Completes when the administrator answers; null when they do at once.
  Future<void>? administratorAnswers;

  /// Takes away what the sandbox is built with on a Mac.
  void loseEngine() {
    engine = const [
      IsolationEngineCheck(name: 'srt', ok: false, detail: 'not installed'),
      IsolationEngineCheck(name: 'Node.js', ok: false, detail: '18.19 is older than 22.12', minimum: '22.12'),
      IsolationEngineCheck(name: 'ripgrep', ok: true, detail: '14.1'),
    ];
    engineInstallCommand = 'brew install node ripgrep && npm install -g @anthropic-ai/sandbox-runtime@0.0.83';
  }

  /// Answers as the Rust daemon does on Linux, where the sandbox is [isReady] or lacks three programs.
  void becomeLinux({bool isReady = true}) {
    IsolationEngineCheck check(String name, String version, {String? minimum}) =>
        IsolationEngineCheck(name: name, ok: isReady, detail: isReady ? version : 'not installed', minimum: minimum);
    engine = [
      const IsolationEngineCheck(name: 'node', ok: true, detail: '22.24.0', minimum: '22.12'),
      const IsolationEngineCheck(name: 'ripgrep', ok: true, detail: '14.1.0'),
      check('srt', '0.0.83'),
      check('bubblewrap', '0.9.0'),
      check('socat', '1.8.0.0'),
    ];
    engineInstallCommand = isReady ? null : 'sudo apt-get install -y bubblewrap socat ripgrep && sudo npm install -g @anthropic-ai/sandbox-runtime@0.0.83';
    profiles = const [
      IsolationProfile(name: 'generic', writable: _writable, unreadable: _onLinux, hosts: [], opensSharedTemp: false),
      IsolationProfile(
        name: 'node',
        writable: _writable,
        unreadable: _onLinux,
        hosts: ['registry.npmjs.org'],
        opensSharedTemp: false,
      ),
    ];
    users = null;
    ownUserAllowed = true;
    canAllowOwnUser = false;
  }

  @override
  Future<SandboxStatus> sandbox() async {
    connection.check();
    if (isUnknown) throw const DaemonTooOld();
    return SandboxStatus(
      IsolationStatusReply(
        engine: engine,
        engineInstallCommand: engineInstallCommand,
        profiles: profiles,
        users: users,
        ownUserAllowed: ownUserAllowed,
        gvisorInstalled: gvisorInstalled,
        refusedAccounts: refusedAccounts,
        accountRefusals: accountRefusals,
      ),
      canAllowOwnUser: canAllowOwnUser,
    );
  }

  static const _writable = ['<run>/work', '<run>/home', '<run>/tmp'];
  static const _onMac = ['/Users', '/Volumes', '/private/tmp', '/private/var/tmp', '/private/var/folders'];
  static const _onLinux = ['/home', '/root', '/media', '/mnt', '/srv', '/tmp', '/var/tmp', '/run'];

  @override
  Future<void> allowOwnUser({required bool allowed}) async {
    connection.check();
    await administratorAnswers;
    if (administratorRefuses) {
      throw const DaemonRefused('cancelled: the administrator did not agree, so nothing was changed');
    }
    ownUserAllowed = allowed;
  }
}

/// The macOS users of a [FakeIsolationClient]: they work, unless told otherwise.
IsolationUsers sandboxUsers({
  bool installed = true,
  bool ok = true,
  List<IsolationUser> users = const [],
  List<String> problems = const [],
  List<String> toolProblems = const [],
  String? fix,
  bool? perTaskUsers,
}) => IsolationUsers(
  installed: installed,
  ok: ok,
  users: users,
  problems: problems,
  toolProblems: toolProblems,
  fix: fix,
  perTaskUsers: perTaskUsers,
);
