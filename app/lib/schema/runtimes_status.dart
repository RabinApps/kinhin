import 'package:kinhin_schema/kinhin_schema.dart';

/// The tools of the runtimes on the daemon's machine: a [RuntimesStatusReply] by runtime.
final class RuntimesStatus {
  /// Creates the answer.
  const RuntimesStatus({required this.homebrew, required this.tools});

  /// The daemon's answer.
  RuntimesStatus.of(RuntimesStatusReply reply)
    : homebrew = reply.homebrew,
      tools = {for (final tool in reply.tools) tool.runtime: RuntimeTool(tool)};

  /// Whether Homebrew is installed, which most installs need.
  final bool homebrew;

  /// The tool of each runtime that needs one.
  final Map<RuntimeId, RuntimeTool> tools;
}

/// The tool behind one runtime, with what only the Mac's tools have and no daemon says yet.
final class RuntimeTool {
  /// Creates the tool.
  const RuntimeTool(this.status, {this.missingPath, this.serviceRunning});

  /// What the daemon says.
  final RuntimeToolStatus status;

  /// The path that `config.yaml` names for it, when nothing is there.
  final String? missingPath;

  /// Whether its service runs; null when it has none.
  final bool? serviceRunning;

  /// Whether the tool is there.
  bool get installed => status.path != null;
}

/// A base image pinned to the exact version its registry serves now.
final class PinnedImage {
  /// Creates the answer.
  const PinnedImage({required this.reference, required this.message});

  /// The reference with its digest.
  final String reference;

  /// What was done, in the daemon's words.
  final String message;
}
