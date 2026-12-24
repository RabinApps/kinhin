import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/toolchains.dart';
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
  late List<RepoToolchains> repos = [
    RepoToolchains(
      pattern: 'acme/web',
      source: ToolchainSource.repoFile,
      specs: const ['node@22', 'pnpm'],
      brew: const ['jq'],
      baseImage: const ToolchainImage(name: 'kinhin-macos-15', sizeGb: 62),
      images: [_image('kinhin-web-abc123', 9.1, const Duration(hours: 2), 'node@22, pnpm')],
    ),
    RepoToolchains(
      pattern: 'acme/api',
      source: ToolchainSource.project,
      specs: const ['go@1.23'],
      stacks: const ['backend'],
      baseImage: const ToolchainImage(name: 'kinhin-linux', sizeGb: 1.8),
      images: [_image('kinhin-api-def456', 0.9, const Duration(days: 1), 'go@1.23')],
    ),
    const RepoToolchains(
      pattern: null,
      source: ToolchainSource.none,
      baseImage: ToolchainImage(name: 'kinhin-linux', sizeGb: 1.8),
    ),
  ];

  /// The images that belong to no `projects:` entry.
  List<ToolchainImage> repoFileImages = const [];

  /// The base images of the runtimes that are set up.
  List<BaseImage> baseImages = const [
    BaseImage(RuntimeId.tart),
    BaseImage(RuntimeId.appleContainer, name: 'kinhin-linux'),
    BaseImage(RuntimeId.docker, name: 'kinhin-ci-linux'),
  ];

  /// What can be installed: a part of the daemon's catalog.
  List<CatalogEntry> catalog = const [
    CatalogEntry(
      id: 'node',
      category: 'languages',
      summary: 'JavaScript runtime (npm included)',
      spec: 'node@22.23.3',
      defaultVersion: '22.23.3',
    ),
    CatalogEntry(id: 'go', category: 'languages', summary: 'Go toolchain', spec: 'go@1.27.2', defaultVersion: '1.27.2'),
    CatalogEntry(id: 'bun', category: 'languages', summary: 'Bun runtime and package manager', spec: 'bun@latest'),
    CatalogEntry(
      id: 'php',
      category: 'languages',
      summary: 'PHP runtime: Homebrew on macOS, apt on Linux (no @version)',
      spec: 'php',
      takesVersion: false,
    ),
    CatalogEntry(
      id: 'pnpm',
      category: 'javascript',
      summary: 'pnpm package manager (global)',
      spec: 'pnpm',
      requires: ['node@22'],
    ),
    CatalogEntry(
      id: 'gradle',
      category: 'build',
      summary: 'Gradle',
      spec: 'gradle@latest',
      requires: ['java@temurin-21'],
    ),
    CatalogEntry(id: 'terraform', category: 'cloud', summary: 'Terraform CLI', spec: 'terraform@latest'),
    CatalogEntry(
      id: 'flutter',
      category: 'stacks',
      summary: 'Flutter SDK via fvm (+ CocoaPods for iOS builds)',
      spec: 'flutter',
      defaultVersion: 'stable',
    ),
    CatalogEntry(
      id: 'react-native',
      category: 'stacks',
      summary: 'Direct React Native (no Expo): watchman, CocoaPods, JDK 17 — add node yourself',
      spec: 'react-native',
      takesVersion: false,
      linux: false,
    ),
  ];

  /// What reading the repositories finds.
  List<RepoInspection> inspections = const [
    RepoInspection(
      repository: 'acme/web',
      pattern: 'acme/web',
      account: 'github',
      hasRepoFile: true,
      findings: [
        ToolchainFinding(spec: 'node@22', source: '.nvmrc', reason: 'names Node 22'),
        ToolchainFinding(spec: 'pnpm', source: 'pnpm-lock.yaml', reason: 'a pnpm lock file'),
      ],
      recommended: ['node@22', 'pnpm'],
      recommendedYaml: 'toolchains:\n  specs: [node@22, pnpm]',
      declared: ['node@22', 'pnpm'],
    ),
    RepoInspection(
      repository: 'acme/api',
      pattern: 'acme/api',
      account: 'gitea',
      findings: [
        ToolchainFinding(spec: 'go@1.23', source: 'go.mod', reason: 'go 1.23'),
        ToolchainFinding(spec: 'node@20', source: 'package.json', reason: 'engines.node is 20'),
      ],
      recommended: ['go@1.23', 'node@20'],
      recommendedYaml: 'toolchains:\n  specs: [go@1.23, node@20]',
      declared: ['go@1.23', 'backend'],
      missing: ['node@20'],
    ),
  ];

  /// While set, reading the repositories takes until it completes.
  Future<void>? inspectionEnds;

  ToolchainImage _image(String name, double sizeGb, Duration unused, String contents) =>
      ToolchainImage(name: name, sizeGb: sizeGb, lastUsed: now().subtract(unused), contents: contents);

  @override
  Future<ToolchainsOverview> overview() async {
    connection.check();
    return ToolchainsOverview(repos: repos, repoFileImages: repoFileImages, baseImages: baseImages, catalog: catalog);
  }

  @override
  Future<List<RepoInspection>> inspectRepos() async {
    await inspectionEnds;
    connection.check();
    return inspections;
  }
}
