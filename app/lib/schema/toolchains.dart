import 'package:kinhin_schema/kinhin_schema.dart';

/// Where the toolchains of a repository come from.
enum ToolchainSource {
  /// The repository's own `.kinhin/config.yml`, read at each job's branch or tag.
  repoFile,

  /// The `toolchains:` of its `projects:` entry.
  project,

  /// Nowhere: its jobs use the base image.
  none,
}

/// An image on the daemon's machine.
final class ToolchainImage {
  /// Creates the answer.
  const ToolchainImage({required this.name, this.sizeGb, this.lastUsed, this.contents = ''});

  /// Its name.
  final String name;

  /// Its size on disk; null when the runtime does not say.
  final double? sizeGb;

  /// When a job last used it; null for a base image.
  final DateTime? lastUsed;

  /// The toolchains baked into it, such as `go@1.23`. Empty for a base image.
  final String contents;
}

/// How the toolchains of one `projects:` entry resolve, or of every repository that no entry covers.
final class RepoToolchains {
  /// Creates the answer.
  const RepoToolchains({
    required this.pattern,
    required this.source,
    this.specs = const [],
    this.brew = const [],
    this.stacks = const [],
    this.images = const [],
    this.baseImage,
  });

  /// `owner/name` or `owner/*`; null for the repositories that no entry covers.
  final String? pattern;

  /// Where they come from.
  final ToolchainSource source;

  /// The tools of the entry's own `toolchains:`.
  final List<String> specs;

  /// Its Homebrew formulas.
  final List<String> brew;

  /// Its stacks.
  final List<String> stacks;

  /// The images baked for it.
  final List<ToolchainImage> images;

  /// The image its jobs start from; null when the daemon does not say.
  final ToolchainImage? baseImage;
}

/// The base image of a runtime that is set up.
final class BaseImage {
  /// Creates the answer.
  const BaseImage(this.runtime, {this.name});

  /// The runtime.
  final RuntimeId runtime;

  /// The configured image; null for the default one, and for macOS, whose image kinhin builds itself.
  final String? name;
}

/// A tool or stack that kinhin can install.
final class CatalogEntry {
  /// Creates the answer.
  const CatalogEntry({
    required this.id,
    required this.category,
    required this.summary,
    required this.spec,
    this.takesVersion = true,
    this.defaultVersion,
    this.macos = true,
    this.linux = true,
    this.requires = const [],
  });

  /// Its name in `specs:` or `stacks:`.
  final String id;

  /// The group it is shown in: `languages`, `javascript`, `build`, `cloud` or `stacks`. A newer daemon may add one.
  final String category;

  /// What it is, in the daemon's words.
  final String summary;

  /// What to write in the config: `node@22.23.3`.
  final String spec;

  /// Whether it can have an `@version`.
  final bool takesVersion;

  /// The version without one; null for the newest.
  final String? defaultVersion;

  /// Whether it installs in a macOS image.
  final bool macos;

  /// Whether it installs in a Linux image.
  final bool linux;

  /// Entries that must be listed too, such as `node@22`. They are never installed by themselves.
  final List<String> requires;
}

/// How toolchains resolve for each repository, the images there are, and what can be installed.
final class ToolchainsOverview {
  /// Creates the answer.
  const ToolchainsOverview({
    required this.repos,
    required this.baseImages,
    required this.catalog,
    this.repoFileImages = const [],
  });

  /// One for each `projects:` entry in its order, then the one for all other repositories. Empty when `config.yaml` does
  /// not load.
  final List<RepoToolchains> repos;

  /// Images baked from a repository's own file, which belong to no entry.
  final List<ToolchainImage> repoFileImages;

  /// One for each runtime that is set up. Empty when `config.yaml` does not load.
  final List<BaseImage> baseImages;

  /// Everything that can be installed.
  final List<CatalogEntry> catalog;
}

/// A toolchain that a repository's files ask for.
final class ToolchainFinding {
  /// Creates the answer.
  const ToolchainFinding({required this.spec, required this.source, required this.reason});

  /// The toolchain: `node@20`.
  final String spec;

  /// The file that asks for it.
  final String source;

  /// Why, in the daemon's words.
  final String reason;
}

/// What the files of one repository need, beside what its configuration declares.
final class RepoInspection {
  /// Creates the answer.
  const RepoInspection({
    required this.repository,
    required this.pattern,
    this.account = '',
    this.problem,
    this.findings = const [],
    this.recommended = const [],
    this.recommendedYaml = '',
    this.declared = const [],
    this.missing = const [],
    this.hasRepoFile = false,
  });

  /// `owner/name`.
  final String repository;

  /// The `projects:` entry that selected it.
  final String pattern;

  /// The account that sees it; empty when none does.
  final String account;

  /// Why it could not be read, in the daemon's words; null when it was.
  final String? problem;

  /// What its files ask for.
  final List<ToolchainFinding> findings;

  /// The tools and stacks kinhin would declare for it.
  final List<String> recommended;

  /// The same as lines for a config file.
  final String recommendedYaml;

  /// The tools and stacks its configuration declares.
  final List<String> declared;

  /// The recommended ones that are not declared.
  final List<String> missing;

  /// Whether it has a `.kinhin/config.yml`.
  final bool hasRepoFile;
}
