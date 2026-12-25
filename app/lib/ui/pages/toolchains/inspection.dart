import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../state/toolchains_controller.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/code_box.dart';
import '../../components/copy_button.dart';
import '../../components/fields.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'toolchains_text.dart';

/// Reads the repositories on request, and lists what each needs and whether that is declared.
class InspectionCard extends StatelessWidget {
  /// Creates the card.
  const InspectionCard({
    super.key,
    required this.widthClass,
    required this.filter,
    required this.onFilter,
    required this.now,
  });

  /// The window's class.
  final WidthClass widthClass;

  /// The text that the names shown contain.
  final String filter;

  /// Called with a new filter.
  final ValueChanged<String> onFilter;

  /// The clock that "last used" counts to.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final t = context.t.toolchains.inspect;
    final controller = context.watch<ToolchainsController>();
    final repos = controller.inspections;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        if (controller.isInspecting)
          Note(t.running)
        else ...[
          if (repos == null) Note(t.never),
          const SizedBox(height: 8),
          AppButton(
            repos == null ? t.start : t.again,
            small: true,
            onPressed: controller.canAct ? () => runAction(context, controller.inspect, failureTitle: t.failed) : null,
          ),
        ],
        if (repos != null) ..._results(context, repos),
      ],
    );
  }

  List<Widget> _results(BuildContext context, List<ToolchainsInspection> repos) {
    final t = context.t.toolchains.inspect;
    final query = filter.trim().toLowerCase();
    final shown = [
      for (final repo in repos)
        if (repo.repository.toLowerCase().contains(query)) repo,
    ];
    return [
      const SizedBox(height: 12),
      _Summary(repos),
      const SizedBox(height: 12),
      AppTextField(label: '', semanticLabel: t.filter, hint: t.filter, value: filter, onChanged: onFilter),
      for (final repo in shown)
        AppRow(
          key: ValueKey(repo.repository),
          title: repo.repository,
          badge: _CoverageBadge(repo.coverage),
          lines: [context.t.inspectionSummary(repo)],
          onTap: () => showSheet<void>(context, (_) => RepoSheet(repo, now: now)),
        ),
      if (shown.isEmpty) Note(repos.isEmpty ? t.noneSelected : t.noneMatch),
    ];
  }
}

/// How many repositories there are of each kind.
class _Summary extends StatelessWidget {
  const _Summary(this.repos);

  final List<ToolchainsInspection> repos;

  @override
  Widget build(BuildContext context) {
    final t = context.t.toolchains.inspect;
    final colors = context.colors;
    int count(bool Function(ToolchainsInspection) test) => repos.where(test).length;
    int of(RepoCoverage coverage) => count((repo) => repo.coverage == coverage);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        AppBadge(t.repos(n: repos.length)),
        AppBadge(t.owners(n: {for (final repo in repos) repo.repository.split('/').first}.length)),
        AppBadge(t.withRepoFile(n: count((repo) => repo.hasRepoFile))),
        AppBadge(t.withRecommendations(n: of(RepoCoverage.covered) + of(RepoCoverage.missing))),
        AppBadge(t.coveredCount(n: of(RepoCoverage.covered)), color: colors.ok),
        AppBadge(t.missingCount(n: of(RepoCoverage.missing)), color: colors.warn),
        AppBadge(t.notInspectedCount(n: of(RepoCoverage.notInspected)), color: colors.error),
      ],
    );
  }
}

class _CoverageBadge extends StatelessWidget {
  const _CoverageBadge(this.coverage);

  final RepoCoverage coverage;

  @override
  Widget build(BuildContext context) {
    final t = context.t.toolchains.inspect;
    final colors = context.colors;
    return switch (coverage) {
      RepoCoverage.covered => AppBadge(t.covered, color: colors.ok),
      RepoCoverage.missing => AppBadge(t.missing, color: colors.warn),
      RepoCoverage.noRecommendations => AppBadge(t.noRecommendations),
      RepoCoverage.notInspected => AppBadge(t.notInspected, color: colors.error),
    };
  }
}

/// What one repository needs, what is declared for it, and its images.
class RepoSheet extends StatelessWidget {
  /// Creates the sheet.
  const RepoSheet(this.repo, {super.key, required this.now});

  /// The repository.
  final ToolchainsInspection repo;

  /// The clock that "last used" counts to.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final t = context.t.toolchains.inspect;
    final overview = context.watch<ToolchainsController>().value;
    final images = [
      for (final entry in overview?.repos ?? const <ToolchainsProject>[])
        if (entry.pattern == repo.pattern) ...entry.images,
    ];
    return AppSheet(
      title: repo.repository,
      subtitle: '${repo.account ?? '—'} · projects: ${repo.pattern}',
      actions: [AppButton(context.t.common.close, isDefault: true, onPressed: () => Navigator.pop(context))],
      children: [
        if (repo.problem case final problem?)
          Note(problem, color: context.colors.error)
        else ...[
          _Part(t.dependencies, t.dependenciesNote, [
            if (repo.findings.isEmpty) Note(t.noDependencies),
            for (final finding in repo.findings)
              AppRow(title: finding.spec, badge: AppBadge(finding.source), lines: [finding.reason]),
            if (repo.unmatched.isNotEmpty) Note(t.unmatched(names: repo.unmatched.join(', '))),
            if (repo.advice case final advice?) Note(advice),
          ]),
          _Part(
            t.recommended,
            t.recommendedNote,
            repo.recommended.names.isEmpty
                ? [Note(t.nothingToRecommend)]
                : [
                    _Names(repo.recommended.names),
                    CodeBox(repo.recommendedYaml),
                    const SizedBox(height: 8),
                    CopyButton(repo.recommendedYaml, name: t.recommended),
                  ],
          ),
          _Part(t.declared, repo.hasRepoFile ? t.declaredInRepo : t.declaredInConfig, [
            if (repo.repoFileProblem case final problem?) Note(problem, color: context.colors.error),
            if (repo.declared.names.isEmpty) Note(t.noneDeclared) else _Names(repo.declared.names),
            if (repo.coverage == RepoCoverage.missing)
              Note(t.addMissing(names: repo.missing.names.join(', ')), color: context.colors.warn),
          ]),
        ],
        _Part(t.image, t.imageNote, [
          if (images.isEmpty)
            Note(overview?.projectImages ?? true ? t.noImage : context.t.toolchains.repos.noProjectImages),
          for (final image in images) AppRow(title: context.t.imageLine(image, now())),
        ]),
      ],
    );
  }
}

/// A titled part of the sheet.
class _Part extends StatelessWidget {
  const _Part(this.title, this.note, this.children);

  final String title;
  final String note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: text.titleMedium)),
        Text(note, style: text.bodySmall),
        ...children,
      ],
    );
  }
}

class _Names extends StatelessWidget {
  const _Names(this.names);

  final List<String> names;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(spacing: 6, runSpacing: 6, children: [for (final name in names) AppBadge(name)]),
  );
}
