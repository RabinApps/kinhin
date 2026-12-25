import 'package:kinhin_schema/kinhin_schema.dart';

const _nothing = ToolchainsSet(specs: [], stacks: []);

/// What reading a repository that needs nothing finds.
ToolchainsInspection inspection(
  String repository,
  String pattern, {
  String? problem,
  String? repoFileProblem,
  List<String> unmatched = const [],
  String? advice,
}) => ToolchainsInspection(
  repository: repository,
  pattern: pattern,
  problem: problem,
  repoFileProblem: repoFileProblem,
  unmatched: unmatched,
  advice: advice,
  findings: const [],
  recommended: _nothing,
  recommendedYaml: '',
  declared: _nothing,
  missing: _nothing,
  hasRepoFile: repoFileProblem != null,
);
