import 'package:kinhin_schema/kinhin_schema.dart';

import '../../rpc/rpc_failure.dart';
import '../../schema/background_job.dart';
import '../../schema/runtimes_status.dart';
import '../runtimes_client.dart';
import 'fake_config_client.dart';
import 'fake_connection.dart';
import 'fake_jobs_client.dart';

/// The tools of the runtimes, in memory. An install or an image build that succeeds in [FakeJobsClient] shows here.
final class FakeRuntimesClient implements RuntimesClient {
  /// Creates the machine of the design's frames, on [connection]. The labels come from [config].
  FakeRuntimesClient(this.connection, {required this.config, required FakeJobsClient jobs}) {
    jobs.onSucceeded.add(_finish);
  }

  /// Tells it to fail.
  final FakeConnection connection;

  /// The settings of the same daemon.
  final FakeConfigClient config;

  /// Whether Homebrew is installed.
  bool homebrew = true;

  /// The tools that are installed.
  final Set<RuntimeId> installed = {RuntimeId.tart, RuntimeId.appleContainer, RuntimeId.docker};

  /// Why this machine cannot run a tool.
  final Map<RuntimeId, String> blocked = {};

  /// Whether the service of Apple container runs.
  bool containerServiceRunning = true;

  /// Whether Docker Desktop runs.
  bool dockerRunning = false;

  /// The path of `tart` in the settings, when nothing is there.
  String? missingTartPath;

  /// The images that are built, by runtime. A runtime without an entry cannot list them.
  final Map<RuntimeId, Set<String>> builtImages = {
    RuntimeId.tart: {'tahoe-base', 'xcode'},
    RuntimeId.appleContainer: {'kinhin-big:latest'},
    RuntimeId.docker: {'kinhin-ci-linux'},
  };

  @override
  Future<RuntimesStatus> runtimesStatus() async {
    connection.check();
    final settings = (await config.read()).config;
    final fleet = [for (final label in settings?.labels ?? const <Scalar?>[]) '${label?.value}'];
    final linux = [for (final label in fleet) label == 'macos' ? 'linux' : label];
    return RuntimesStatus(
      homebrew: homebrew,
      tools: {
        RuntimeId.tart: _tool(
          RuntimeId.tart,
          path: '/opt/homebrew/bin/tart',
          image: 'tahoe-base',
          labels: fleet,
          missingPath: missingTartPath,
          options: _tartOptions,
        ),
        RuntimeId.appleContainer: _tool(
          RuntimeId.appleContainer,
          path: '/opt/homebrew/bin/container',
          image: 'kinhin-linux:latest',
          labels: [
            ...linux,
            for (final label in settings?.container?.labels ?? const <Scalar?>[])
              if (!linux.contains('${label?.value}')) '${label?.value}',
          ],
          service: containerServiceRunning,
          problem: containerServiceRunning ? null : "The container service isn't running.",
          options: _containerOptions,
        ),
        RuntimeId.docker: _tool(
          RuntimeId.docker,
          path: '/usr/local/bin/docker',
          image: 'kinhin-ci-linux',
          labels: [...linux, 'kinhin-docker'],
          problem: dockerRunning ? null : "Docker Desktop isn't running.",
          appPath: '/Applications/Docker.app',
          options: _dockerOptions,
        ),
      },
    );
  }

  RuntimeTool _tool(
    RuntimeId runtime, {
    required String path,
    required String image,
    required List<String> labels,
    required List<InstallChoice> options,
    bool? service,
    String? problem,
    String? appPath,
    String? missingPath,
  }) {
    final here = installed.contains(runtime);
    return RuntimeTool(
      RuntimeToolStatus(
        runtime: runtime,
        health: !here
            ? RuntimeToolHealth.missing
            : problem == null
            ? RuntimeToolHealth.ready
            : RuntimeToolHealth.broken,
        path: here ? path : null,
        source: here ? 'Homebrew' : null,
        blocked: blocked[runtime],
        problem: here ? problem : null,
        labels: labels,
        image: RunnerImage(
          name: image,
          state: here && (builtImages[runtime]?.contains(image) ?? false)
              ? RunnerImageState.ready
              : RunnerImageState.missing,
        ),
        builtImages: here ? builtImages[runtime]?.toList() : null,
        appPath: here ? appPath : null,
        installOptions: options,
      ),
      missingPath: here ? null : missingPath,
      serviceRunning: here ? service : null,
    );
  }

  @override
  Future<void> startContainerService() async {
    connection.check();
    containerServiceRunning = true;
  }

  @override
  Future<PinnedImage> pinImage(String reference) async {
    connection.check();
    if (!reference.startsWith('ghcr.io/')) throw DaemonRefused("the registry does not know '$reference'");
    final digest = 'ab12' * 16;
    return PinnedImage(
      reference: '${reference.split('@').first.replaceFirst(RegExp(r':[^/:]*$'), '')}@sha256:$digest',
      message: 'Pinned $reference to sha256:ab12ab12….',
    );
  }

  void _finish(JobRequest request) {
    switch (request) {
      case JobRequest(kind: JobKind.installTool, arguments: {'runtime': final String runtime}):
        installed.add(RuntimeId(runtime));
        if (runtime == RuntimeId.docker.raw) dockerRunning = true;
      case JobRequest(
        kind: JobKind.buildImage,
        arguments: {'runtime': final String runtime, 'image': final String image},
      ):
        builtImages.putIfAbsent(RuntimeId(runtime), () => {}).add(image);
      default:
      // Another area's job.
    }
  }

  static const _tartOptions = [
    InstallChoice(
      id: 'tart-brew',
      method: 'brew',
      title: 'tart',
      detail: 'Runs macOS jobs in virtual machines. Installs tart and Softnet, which strict isolation needs.',
      command: 'brew install cirruslabs/cli/tart',
      manualUrl: 'https://tart.run/',
      needsHomebrew: true,
      needsTerminal: false,
    ),
  ];

  static const _containerOptions = [
    InstallChoice(
      id: 'container-brew',
      method: 'brew',
      title: 'Apple container via Homebrew',
      detail: 'Linux containers as lightweight VMs. Installs the container CLI, then starts its system service.',
      command: 'brew install container && container system start --enable-kernel-install',
      manualUrl: 'https://github.com/apple/container/releases',
      needsHomebrew: true,
      needsTerminal: false,
    ),
  ];

  static const _dockerOptions = [
    InstallChoice(
      id: 'docker-desktop',
      method: 'desktop',
      title: 'Docker Desktop',
      detail: 'The standard choice (large download). Open Docker once after installing to finish its setup.',
      command: 'brew install --cask docker-desktop',
      manualUrl: 'https://www.docker.com/products/docker-desktop/',
      needsHomebrew: true,
      needsTerminal: false,
    ),
    InstallChoice(
      id: 'docker-orbstack',
      method: 'orbstack',
      title: 'OrbStack',
      detail: 'A faster, lighter Docker for Mac. Open OrbStack once after installing.',
      command: 'brew install --cask orbstack',
      manualUrl: 'https://orbstack.dev/download',
      needsHomebrew: true,
      needsTerminal: false,
    ),
    InstallChoice(
      id: 'docker-engine',
      method: 'engine',
      title: 'Docker Engine',
      detail: "Runs Linux jobs in containers. Follow Docker's instructions, then add your user to the docker group.",
      command: 'kinhin setup repair docker',
      needsHomebrew: false,
      needsTerminal: true,
      manualUrl: 'https://docs.docker.com/engine/install/',
    ),
  ];
}
