import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/toolchains.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'toolchains_text.dart';

/// Each `projects:` entry with its toolchains and images.
class ReposCard extends StatelessWidget {
  /// Creates the card. Without [repos] it says that `config.yaml` cannot be read.
  const ReposCard(this.repos, {super.key, required this.widthClass, required this.now});

  /// The entries, then all other repositories.
  final List<RepoToolchains>? repos;

  /// The window's class.
  final WidthClass widthClass;

  /// The time that "last used" counts to.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final words = context.t.toolchains.repos;
    final repos = this.repos;
    return AppCard(
      widthClass: widthClass,
      title: words.title,
      subtitle: repos == null ? null : words.derived(n: repos.where((repo) => repo.images.isNotEmpty).length),
      children: [
        if (repos == null) Note(words.unreadable, color: context.colors.error),
        for (final repo in repos ?? const <RepoToolchains>[]) _row(context.t, repo),
      ],
    );
  }

  Widget _row(Translations t, RepoToolchains repo) {
    final regular = widthClass == WidthClass.regular;
    final images = t.imageLines(repo, now);
    return AppRow(
      key: ValueKey(repo.pattern),
      title: repo.pattern ?? t.toolchains.repos.others,
      value: regular ? t.toolchainSource(repo) : null,
      lines: [
        if (!regular) t.toolchainSource(repo),
        t.toolchainDetail(repo),
        t.toolchainNames(repo),
        if (regular) images.join(' · ') else ...images,
      ],
    );
  }
}

/// The images baked from repositories' own files, which belong to no entry.
class RepoFileImagesCard extends StatelessWidget {
  /// Creates the card.
  const RepoFileImagesCard(this.images, {super.key, required this.widthClass, required this.now});

  /// The images.
  final List<ToolchainImage> images;

  /// The window's class.
  final WidthClass widthClass;

  /// The time that "last used" counts to.
  final DateTime now;

  @override
  Widget build(BuildContext context) => AppCard(
    widthClass: widthClass,
    title: context.t.toolchains.images.repoFileTitle,
    subtitle: context.t.toolchains.images.repoFileSubtitle,
    children: [
      for (final image in images) AppRow(title: context.t.imageLine(image, now), lines: [image.contents]),
    ],
  );
}
