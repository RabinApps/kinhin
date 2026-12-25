import 'package:kinhin_schema/kinhin_schema.dart';

/// Tells which toolchains the jobs of each repository find in their image.
abstract interface class ToolchainsClient {
  /// What is configured, baked and available. Reads only this machine.
  Future<ToolchainsOverviewReply> overview();

  /// Reads the files of every repository that a `projects:` entry selects, and says what each needs. Asks the forges, so
  /// it takes a while.
  Future<List<ToolchainsInspection>> inspectRepos();
}
