import 'package:kinhin_schema/kinhin_schema.dart';

import '../../../i18n/translations.g.dart';
import '../../words/common_words.dart';

/// Lines for a config file, with what they do.
typedef ConfigExample = ({String title, String note, String yaml});

/// Whether a repository's configuration declares what its files need.
enum RepoCoverage {
  /// All of it.
  covered,

  /// Not all of it.
  missing,

  /// Its files need nothing that kinhin knows.
  noRecommendations,

  /// It could not be read.
  notInspected,
}

/// The coverage of a repository.
extension RepoInspectionCoverage on ToolchainsInspection {
  /// Whether the configuration declares what the files need.
  RepoCoverage get coverage {
    if (problem != null) return RepoCoverage.notInspected;
    if (recommended.names.isEmpty) return RepoCoverage.noRecommendations;
    return missing.names.isEmpty ? RepoCoverage.covered : RepoCoverage.missing;
  }
}

/// The tools and stacks of a set, in one list.
extension ToolchainsNames on ToolchainsSet {
  /// Their names as the config has them.
  List<String> get names => [...specs, ...stacks];
}

/// The words of the Toolchains page.
extension ToolchainsText on Translations {
  /// Where a repository's toolchains come from, in a few words.
  String toolchainSource(ToolchainsProject repo) => switch (repo) {
    ToolchainsProject(pattern: null) => toolchains.repos.source.others,
    ToolchainsProject(source: ToolchainsSource.repoFile) => toolchains.repos.source.repoFile,
    ToolchainsProject(source: ToolchainsSource.project) => toolchains.repos.source.project,
    _ => toolchains.repos.source.none,
  };

  /// What that means for its jobs.
  String toolchainDetail(ToolchainsProject repo) {
    final words = toolchains.repos.detail;
    return switch (repo) {
      ToolchainsProject(pattern: null) => words.others.withoutTicks,
      ToolchainsProject(source: ToolchainsSource.repoFile) =>
        repo.specs.isEmpty && repo.brew.isEmpty && repo.stacks.isEmpty ? words.repoFile : words.repoFileWithFallback,
      ToolchainsProject(source: ToolchainsSource.project) => words.project,
      _ => words.none,
    };
  }

  /// `Tools node@22 pnpm · Homebrew jq`; empty when none are configured.
  String toolchainNames(ToolchainsProject repo) => [
    if (repo.specs.isNotEmpty) toolchains.repos.tools(names: repo.specs.join(' ')),
    if (repo.brew.isNotEmpty) toolchains.repos.homebrew(names: repo.brew.join(' ')),
    if (repo.stacks.isNotEmpty) toolchains.repos.stacks(names: repo.stacks.join(' ')),
  ].join(' · ');

  /// The base image and the images baked from it, one line each.
  List<String> imageLines(ToolchainsProject repo, DateTime now) => [
    if (repo.baseImage case final image?) toolchains.repos.baseImage(name: image),
    for (final image in repo.images) toolchains.repos.derivedImage(name: imageLine(image, now)),
  ];

  /// `kinhin-web-abc123 · 9.1 GB · last used 2 hours ago`, without what is not known.
  String imageLine(ToolchainsImage image, DateTime now) => [
    image.name,
    if (image.sizeGb case final size?) toolchains.images.size(n: size),
    if (image.lastUsed case final date?) toolchains.images.lastUsed(when: _ago(now.difference(date.toDateTime()))),
    ?switch (image.state) {
      ToolchainsImageState.building => toolchains.images.building,
      ToolchainsImageState.missing => toolchains.images.missing,
      ToolchainsImageState.failed => toolchains.images.failed(reason: image.problem ?? ''),
      ToolchainsImageState.unclear => toolchains.images.unclear(reason: image.problem ?? ''),
      _ => null,
    },
  ].join(' · ');

  String _ago(Duration time) => switch (time) {
    < const Duration(minutes: 1) => toolchains.images.justNow,
    < const Duration(hours: 1) => toolchains.images.minutesAgo(n: time.inMinutes),
    < const Duration(days: 1) => toolchains.images.hoursAgo(n: time.inHours),
    _ => toolchains.images.daysAgo(n: time.inDays),
  };

  /// The name of the base image of [runtime], as part of a sentence.
  String baseImageName(RuntimeId runtime) => switch (runtime) {
    RuntimeId.tart => toolchains.base.macos,
    RuntimeId.appleContainer => toolchains.base.appleContainer,
    RuntimeId.docker => toolchains.base.docker,
    _ => runtimeName(runtime),
  };

  /// The name of a group of the catalog. One that this version does not know keeps the daemon's name.
  String catalogGroup(String category) => switch (category) {
    'languages' => toolchains.catalog.languages,
    'javascript' => toolchains.catalog.javascript,
    'build' => toolchains.catalog.build,
    'cloud' => toolchains.catalog.cloud,
    'stacks' => toolchains.catalog.stacks,
    _ => category,
  };

  /// The version an entry gets when none is written.
  String catalogVersion(ToolchainsCatalogEntry entry) =>
      entry.takesVersion ? entry.defaultVersion ?? toolchains.catalog.latest : toolchains.catalog.noVersion;

  /// What an entry is, where it installs and what it needs, one line each.
  List<String> catalogLines(ToolchainsCatalogEntry entry) => [
    entry.summary,
    switch (entry) {
      ToolchainsCatalogEntry(macos: true, linux: true) => toolchains.catalog.bothSystems,
      ToolchainsCatalogEntry(macos: true) => toolchains.catalog.macosOnly,
      _ => toolchains.catalog.linuxOnly,
    },
    if (entry.requires.isNotEmpty) toolchains.catalog.requires(names: entry.requires.join(', ')),
  ];

  /// What was found in a repository, in one line.
  String inspectionSummary(ToolchainsInspection repo) {
    final names = repo.recommended.names.join(', ');
    return switch (repo.coverage) {
      RepoCoverage.covered => toolchains.inspect.allDeclared(names: names),
      RepoCoverage.missing => toolchains.inspect.someMissing(names: names, missing: repo.missing.names.join(', ')),
      RepoCoverage.noRecommendations => toolchains.inspect.nothingFound,
      RepoCoverage.notInspected => repo.problem!,
    };
  }

  /// The three ways to choose toolchains. [onMac] is whether the daemon runs on a Mac.
  List<ConfigExample> guideExamples({required bool onMac}) => [
    (
      title: toolchains.guide.repoFile.title,
      note: toolchains.guide.repoFile.note,
      yaml: 'toolchains:\n  specs: [go@1.22.5, node@20]',
    ),
    (
      title: toolchains.guide.honor.title,
      note: onMac ? toolchains.guide.honor.note : toolchains.guide.honor.noteMachine,
      yaml: 'projects:\n  - pattern: "acme/api"\n    repo_file: true',
    ),
    (
      title: toolchains.guide.direct.title,
      note: toolchains.guide.direct.note,
      yaml: 'projects:\n  - pattern: "acme/api"\n    toolchains:\n      specs: [go@1.22.5, node@20]',
    ),
  ];

  /// Examples for a repository's file. Each lists what its tools need, because nothing is installed by itself.
  List<ConfigExample> catalogExamples() => [
    (
      title: toolchains.catalog.goNode.title,
      note: toolchains.catalog.goNode.note,
      yaml: 'toolchains:\n  specs: [go@1.22.5, node@20]',
    ),
    (
      title: toolchains.catalog.web.title,
      note: toolchains.catalog.web.note,
      yaml: 'toolchains:\n  specs: [node@22, pnpm, playwright]',
    ),
    (
      title: toolchains.catalog.flutter.title,
      note: toolchains.catalog.flutter.note,
      yaml: 'toolchains:\n  stacks: [flutter@3.24.0]',
    ),
    (
      title: toolchains.catalog.expo.title,
      note: toolchains.catalog.expo.note,
      yaml: 'toolchains:\n  specs: [node@22]\n  stacks: [expo]',
    ),
    (
      title: toolchains.catalog.jvm.title,
      note: toolchains.catalog.jvm.note,
      yaml: 'toolchains:\n  specs: [java@temurin-21, gradle]',
    ),
  ];
}
