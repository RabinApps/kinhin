import 'package:kinhin_schema/kinhin_schema.dart';

import '../toolchains_client.dart';
import 'fake_connection.dart';

/// The Toolchains page, in memory.
final class FakeToolchainsClient implements ToolchainsClient {
  /// Creates it on [connection].
  FakeToolchainsClient(this.connection);

  /// Tells it to fail.
  final FakeConnection connection;

  /// The date that "last used" counts to.
  DateTime Function() now = DateTime.now;

  /// The repositories; empty stands for a `config.yaml` without projects, or one that does not load.
  late List<ToolchainsProject> repos = [
    ToolchainsProject(
      stacks: const [],
      shareCache: false,
      pattern: 'acme/web',
      source: ToolchainsSource.repoFile,
      specs: const ['node@22', 'pnpm'],
      brew: const ['jq'],
      baseImage: 'kinhin-macos-15',
      images: [_image('kinhin-web-abc123', 9, const Duration(hours: 2), 'node@22, pnpm')],
    ),
    ToolchainsProject(
      brew: const [],
      shareCache: false,
      pattern: 'acme/api',
      source: ToolchainsSource.project,
      specs: const ['go@1.23'],
      stacks: const ['backend'],
      baseImage: 'kinhin-linux',
      images: [_image('kinhin-api-def456', 2, const Duration(days: 1), 'go@1.23')],
    ),
    const ToolchainsProject(
      specs: [],
      brew: [],
      stacks: [],
      images: [],
      shareCache: false,
      pattern: null,
      source: ToolchainsSource.none,
      baseImage: 'kinhin-linux',
    ),
  ];

  /// Whether any job runs where an image can be made for a repository.
  bool makesImages = true;

  /// The images that belong to no `projects:` entry.
  List<ToolchainsImage> repoFileImages = const [];

  /// The base images of the runtimes that are set up.
  List<ToolchainsBaseImage> baseImages = const [
    ToolchainsBaseImage(runtime: RuntimeId.tart, name: 'kinhin-macos-15'),
    ToolchainsBaseImage(runtime: RuntimeId.appleContainer, name: 'kinhin-linux'),
    ToolchainsBaseImage(runtime: RuntimeId.docker, name: 'kinhin-ci-linux'),
  ];

  /// What can be installed: a part of the daemon's catalog.
  List<ToolchainsCatalogEntry> catalog = const [
    ToolchainsCatalogEntry(
      takesVersion: true,
      macos: true,
      linux: true,
      requires: [],
      id: 'node',
      category: 'languages',
      summary: 'JavaScript runtime (npm included)',
      spec: 'node@22.23.3',
      defaultVersion: '22.23.3',
    ),
    ToolchainsCatalogEntry(
      takesVersion: true,
      macos: true,
      linux: true,
      requires: [],
      id: 'go',
      category: 'languages',
      summary: 'Go toolchain',
      spec: 'go@1.27.2',
      defaultVersion: '1.27.2',
    ),
    ToolchainsCatalogEntry(
      takesVersion: true,
      macos: true,
      linux: true,
      requires: [],
      id: 'bun',
      category: 'languages',
      summary: 'Bun runtime and package manager',
      spec: 'bun@latest',
    ),
    ToolchainsCatalogEntry(
      macos: true,
      linux: true,
      requires: [],
      id: 'php',
      category: 'languages',
      summary: 'PHP runtime: Homebrew on macOS, apt on Linux (no @version)',
      spec: 'php',
      takesVersion: false,
    ),
    ToolchainsCatalogEntry(
      takesVersion: true,
      macos: true,
      linux: true,
      id: 'pnpm',
      category: 'javascript',
      summary: 'pnpm package manager (global)',
      spec: 'pnpm',
      requires: ['node@22'],
    ),
    ToolchainsCatalogEntry(
      takesVersion: true,
      macos: true,
      linux: true,
      id: 'gradle',
      category: 'build',
      summary: 'Gradle',
      spec: 'gradle@latest',
      requires: ['java@temurin-21'],
    ),
    ToolchainsCatalogEntry(
      takesVersion: true,
      macos: true,
      linux: true,
      requires: [],
      id: 'terraform',
      category: 'cloud',
      summary: 'Terraform CLI',
      spec: 'terraform@latest',
    ),
    ToolchainsCatalogEntry(
      takesVersion: true,
      macos: true,
      linux: true,
      requires: [],
      id: 'flutter',
      category: 'stacks',
      summary: 'Flutter SDK via fvm (+ CocoaPods for iOS builds)',
      spec: 'flutter',
      defaultVersion: 'stable',
    ),
    ToolchainsCatalogEntry(
      macos: true,
      requires: [],
      id: 'react-native',
      category: 'stacks',
      summary: 'Direct React Native (no Expo): watchman, CocoaPods, JDK 17 — add node yourself',
      spec: 'react-native',
      takesVersion: false,
      linux: false,
    ),
  ];

  /// What reading the repositories finds.
  List<ToolchainsInspection> inspections = const [
    ToolchainsInspection(
      missing: ToolchainsSet(specs: [], stacks: []),
      unmatched: [],
      repository: 'acme/web',
      pattern: 'acme/web',
      account: 'github',
      hasRepoFile: true,
      findings: [
        ToolchainsFinding(spec: 'node@22', source: '.nvmrc', reason: 'names Node 22'),
        ToolchainsFinding(spec: 'pnpm', source: 'pnpm-lock.yaml', reason: 'a pnpm lock file'),
      ],
      recommended: ToolchainsSet(specs: ['node@22', 'pnpm'], stacks: []),
      recommendedYaml: 'toolchains:\n  specs: [node@22, pnpm]',
      declared: ToolchainsSet(specs: ['node@22', 'pnpm'], stacks: []),
    ),
    ToolchainsInspection(
      unmatched: [],
      hasRepoFile: false,
      repository: 'acme/api',
      pattern: 'acme/api',
      account: 'gitea',
      findings: [
        ToolchainsFinding(spec: 'go@1.23', source: 'go.mod', reason: 'go 1.23'),
        ToolchainsFinding(spec: 'node@20', source: 'package.json', reason: 'engines.node is 20'),
      ],
      recommended: ToolchainsSet(specs: ['go@1.23', 'node@20'], stacks: []),
      recommendedYaml: 'toolchains:\n  specs: [go@1.23, node@20]',
      declared: ToolchainsSet(specs: ['go@1.23'], stacks: ['backend']),
      missing: ToolchainsSet(specs: ['node@20'], stacks: []),
    ),
  ];

  /// While set, reading the repositories takes until it completes.
  Future<void>? inspectionEnds;

  ToolchainsImage _image(String name, int sizeGb, Duration unused, String contents) => ToolchainsImage(
    name: name,
    sizeGb: sizeGb,
    lastUsed: ReferenceDate.fromDateTime(now().subtract(unused)),
    contents: contents,
    state: ToolchainsImageState.ready,
  );

  @override
  Future<ToolchainsOverviewReply> overview() async {
    connection.check();
    return ToolchainsOverviewReply(
      projectImages: makesImages,
      repos: repos,
      repoFileImages: repoFileImages,
      baseImages: baseImages,
      catalog: catalog,
    );
  }

  @override
  Future<List<ToolchainsInspection>> inspectRepos() async {
    await inspectionEnds;
    connection.check();
    return inspections;
  }
}
