import '../client/toolchains_client.dart';
import '../schema/toolchains.dart';
import 'live_controller.dart';

/// The toolchains of each repository, and what the last look at the repositories found.
final class ToolchainsController extends LiveController<ToolchainsOverview> {
  /// Creates the controller. A look lists the images on disk, so it looks less often than others do.
  ToolchainsController(this._client) : super(watchedInterval: const Duration(seconds: 15));

  final ToolchainsClient _client;

  /// What the repositories need; null before the first [inspect].
  List<RepoInspection>? get inspections => _inspections;
  List<RepoInspection>? _inspections;

  /// Whether the repositories are being read.
  bool get isInspecting => pending == #inspect;

  @override
  Future<ToolchainsOverview> fetch() => _client.overview();

  /// Reads the repositories. When that fails, the result of the time before stays.
  Future<void> inspect() => act(#inspect, () async => _inspections = await _client.inspectRepos());
}
