import 'package:kinhin_schema/kinhin_schema.dart';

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
  final Map<RuntimeId, SetupToolState> tools = {
    RuntimeId.tart: SetupToolState.missing,
    RuntimeId.appleContainer: SetupToolState.missing,
    RuntimeId.docker: SetupToolState.missing,
  };

  /// How far tart's image is.
  RunnerImageState imageState = RunnerImageState.missing;

  /// Whether Homebrew is installed.
  bool hasHomebrew = true;

  @override
  Future<List<StoredCredential>> credentialStatus() async {
    connection.check();
    return [
      for (final MapEntry(key: name, value: forge) in {
        for (final forge in ForgeId.known) forge.raw: forge,
        ...stored,
      }.entries)
        StoredCredential(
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
  Future<ForgeProbeReply> probeForge(ForgeProbeRequest request) async {
    connection.check();
    probes++;
    if (request.token case final token? when refuses(token)) return const ForgeProbeReply(problem: '401 unauthorized');
    final repositories = [
      for (final name in const ['web', 'api', 'infra', 'docs', 'mobile', 'platform']) 'acme/$name',
      for (var i = 1; i <= 18; i++) 'acme/service-$i',
    ];
    return ForgeProbeReply(
      repositories: repositories,
      visible: repositories.length,
      check: switch (request.scope) {
        final scope? => ForgeProbeCheck(
          ok: scopeProblem == null,
          message: scopeProblem ?? 'Token works against $scope',
        ),
        null => null,
      },
    );
  }

  @override
  Future<SetupStatusReply> setupStatus() async {
    connection.check();
    return SetupStatusReply(
      tools: [
        for (final MapEntry(key: runtime, value: state) in tools.entries)
          SetupToolStatus(
            runtime: runtime,
            state: state,
            problem: state == SetupToolState.unsupported ? 'needs macOS 26 on Apple silicon' : null,
            options: _options[runtime]!,
            image: runtime == RuntimeId.tart
                ? RunnerImage(name: 'tahoe-base', state: imageState)
                : const RunnerImage(name: 'kinhin-ci-linux', state: RunnerImageState.missing),
          ),
      ],
      homebrew: hasHomebrew,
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
        tools[RuntimeId(job.arguments['runtime']! as String)] = SetupToolState.installed;
      case JobKind.buildImage when job.arguments['runtime'] == RuntimeId.tart.raw:
        imageState = RunnerImageState.ready;
      default:
    }
  }

  static const _options = {
    RuntimeId.tart: [
      InstallChoice(
        id: 'brew',
        method: 'brew',
        title: 'tart via Homebrew',
        detail: 'Runs macOS jobs in virtual machines. Installs tart and Softnet.',
        command: 'brew install openai/tools/tart openai/tools/softnet',
        manualUrl: 'https://tart.run/',
        needsHomebrew: true,
        needsTerminal: false,
      ),
    ],
    RuntimeId.appleContainer: [
      InstallChoice(
        id: 'brew',
        method: 'brew',
        title: 'Apple container via Homebrew',
        detail: 'Linux containers as lightweight VMs. Installs the container CLI, then starts its system service.',
        command: 'brew install container && container system start --enable-kernel-install',
        manualUrl: 'https://github.com/apple/container/releases',
        needsHomebrew: true,
        needsTerminal: false,
      ),
    ],
    RuntimeId.docker: [
      InstallChoice(
        id: 'desktop',
        method: 'desktop',
        title: 'Docker Desktop',
        detail: 'The standard choice (large download). Open Docker once after installing to finish its setup.',
        command: 'brew install --cask docker-desktop',
        manualUrl: 'https://www.docker.com/products/docker-desktop/',
        needsHomebrew: true,
        needsTerminal: false,
      ),
      InstallChoice(
        id: 'colima',
        method: 'colima',
        title: 'Colima + Docker CLI',
        detail: 'Command-line only, no app. Installs colima and docker, then starts colima.',
        command: 'brew install colima docker && colima start',
        manualUrl: 'https://github.com/abiosoft/colima',
        needsHomebrew: true,
        needsTerminal: false,
      ),
    ],
  };
}
