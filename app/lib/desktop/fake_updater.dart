import 'updater.dart';

/// An updater for tests, which finds what the test says.
final class FakeUpdater implements Updater {
  /// Creates the updater. It cannot update the app if not [canUpdate].
  FakeUpdater({this.canUpdate = true, this.lastChecked});

  /// Whether this copy of the app can update itself.
  final bool canUpdate;

  /// When it checked last.
  DateTime? lastChecked;

  /// Whether a check can start now.
  bool canCheck = true;

  /// How often it was started.
  int starts = 0;

  /// How often a check began because somebody asked for it.
  int checks = 0;

  /// Tells that a check found a release.
  late void Function(String version) find;

  /// Tells that a check found nothing newer.
  late void Function() findNothing;
  late void Function({String? failure, DateTime? lastChecked}) _onFinished;

  /// Ends a check, with the reason if it failed.
  void finish({String? failure}) => _onFinished(failure: failure, lastChecked: lastChecked);

  @override
  void listen({
    required void Function(String version) onFound,
    required void Function() onNone,
    required void Function({String? failure, DateTime? lastChecked}) onFinished,
  }) {
    find = onFound;
    findNothing = onNone;
    _onFinished = onFinished;
  }

  @override
  Future<UpdaterStart> start() async {
    starts++;
    return UpdaterStart(canUpdate: canUpdate, lastChecked: lastChecked);
  }

  @override
  Future<bool> check() async {
    if (canCheck) checks++;
    return canCheck;
  }
}
