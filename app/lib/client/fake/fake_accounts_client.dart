import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/accounts.dart';
import '../../schema/background_job.dart';
import '../accounts_client.dart';
import 'fake_connection.dart';

/// The Accounts page and the setup wizard, in memory. It knows which accounts have a token, and forgets the token itself.
final class FakeAccountsClient implements AccountsClient {
  /// Creates it on [connection]. `onSetupFinished` is called by [finishSetup].
  FakeAccountsClient(this.connection, {this._onSetupFinished});

  /// Tells it to fail.
  final FakeConnection connection;

  final void Function()? _onSetupFinished;

  /// The accounts that have a token, with their forges.
  final Map<String, ForgeId> stored = {'github': ForgeId.github, 'gitlab': ForgeId.gitlab};

  /// While set, the credential store is locked, for this reason.
  String? locked;

  /// Whether the forges refuse a token. They accept all but `bad`.
  bool Function(String token) refuses = (token) => token == 'bad';

  /// While set, no token can manage runners, for this reason.
  String? scopeProblem;

  /// How many times a forge was asked.
  int probes = 0;

  /// The tools that are installed.
  final Map<RuntimeId, ToolState> tools = {
    RuntimeId.tart: ToolState.missing,
    RuntimeId.appleContainer: ToolState.missing,
    RuntimeId.docker: ToolState.missing,
  };

  /// How far tart's image is.
  SetupImageState imageState = SetupImageState.missing;

  /// Whether Homebrew is installed.
  bool hasHomebrew = true;

  @override
  Future<List<Credential>> credentialStatus() async {
    connection.check();
    return [
      for (final MapEntry(key: name, value: forge) in {
        for (final forge in ForgeId.known) forge.raw: forge,
        ...stored,
      }.entries)
        Credential(
          forge: forge,
          name: name,
          state: locked != null
              ? CredentialState.locked
              : stored.containsKey(name)
              ? CredentialState.present
              : CredentialState.missing,
          problem: locked,
        ),
    ];
  }

  @override
  Future<void> setCredential(ForgeId forge, String name, String token) async {
    connection.check();
    stored[name] = forge;
  }

  @override
  Future<void> deleteCredential(ForgeId forge, String name) async {
    connection.check();
    stored.remove(name);
  }

  @override
  Future<ForgeProbe> probeForge(AccountTarget target, {String? token}) async {
    connection.check();
    probes++;
    if (token != null && refuses(token)) return const ForgeProbe(problem: '401 unauthorized');
    final repositories = [
      for (final name in const ['web', 'api', 'infra', 'docs', 'mobile', 'platform']) 'acme/$name',
      for (var i = 1; i <= 18; i++) 'acme/service-$i',
    ];
    return ForgeProbe(
      repositories: repositories,
      visible: repositories.length,
      check: target.scope.isEmpty || target.forge == ForgeId.gitea || target.forge == ForgeId.forgejo
          ? null
          : TokenCheck(ok: scopeProblem == null, message: scopeProblem ?? 'Token works against ${target.scope}'),
    );
  }

  @override
  Future<SetupStatus> setupStatus() async {
    connection.check();
    return SetupStatus(
      tools: [
        for (final MapEntry(key: runtime, value: state) in tools.entries)
          SetupTool(
            runtime: runtime,
            state: state,
            problem: state == ToolState.unsupported ? 'needs macOS 26 on Apple silicon' : null,
            options: _options[runtime]!,
          ),
      ],
      image: 'tahoe-base',
      imageState: imageState,
      hasHomebrew: hasHomebrew,
    );
  }

  @override
  Future<void> finishSetup() async {
    connection.check();
    _onSetupFinished?.call();
  }

  /// Shows the effect of a finished [job]: the tool or the image is there.
  void onJobSucceeded(JobRequest job) {
    switch (job.kind) {
      case JobKind.installTool:
        tools[RuntimeId(job.arguments['runtime']! as String)] = ToolState.installed;
      case JobKind.buildImage when job.arguments['runtime'] == RuntimeId.tart.raw:
        imageState = SetupImageState.ready;
      default:
    }
  }

  static final _options = {
    RuntimeId.tart: [
      InstallOption(
        method: 'brew',
        title: 'tart via Homebrew',
        detail: 'Runs macOS jobs in virtual machines. Installs tart and Softnet.',
        command: 'brew install openai/tools/tart openai/tools/softnet',
        download: Uri.parse('https://tart.run/'),
        needsHomebrew: true,
      ),
    ],
    RuntimeId.appleContainer: [
      InstallOption(
        method: 'brew',
        title: 'Apple container via Homebrew',
        detail: 'Linux containers as lightweight VMs. Installs the container CLI, then starts its system service.',
        command: 'brew install container && container system start --enable-kernel-install',
        download: Uri.parse('https://github.com/apple/container/releases'),
        needsHomebrew: true,
      ),
    ],
    RuntimeId.docker: [
      InstallOption(
        method: 'desktop',
        title: 'Docker Desktop',
        detail: 'The standard choice (large download). Open Docker once after installing to finish its setup.',
        command: 'brew install --cask docker-desktop',
        download: Uri.parse('https://www.docker.com/products/docker-desktop/'),
        needsHomebrew: true,
      ),
      InstallOption(
        method: 'colima',
        title: 'Colima + Docker CLI',
        detail: 'Command-line only, no app. Installs colima and docker, then starts colima.',
        command: 'brew install colima docker && colima start',
        download: Uri.parse('https://github.com/abiosoft/colima'),
        needsHomebrew: true,
      ),
    ],
  };
}
