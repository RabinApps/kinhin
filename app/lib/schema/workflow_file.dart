/// A workflow file as the daemon read it.
final class WorkflowFile {
  /// Creates the workflow.
  const WorkflowFile({required this.path, required this.name, required this.jobs});

  /// Where it is.
  final String path;

  /// Its name.
  final String name;

  /// The names of its jobs, by id.
  final Map<String, String> jobs;
}
