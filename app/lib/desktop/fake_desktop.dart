import 'desktop.dart';

/// A desktop for tests: it notes what it was asked to open and chooses what it was told to.
final class FakeDesktop implements Desktop {
  /// Everything that was opened, in order.
  final List<String> opened = [];

  /// Whether opening works.
  bool canOpen = true;

  /// The next choice; null for a user who changes their mind.
  String? choice;

  @override
  String architecture = 'arm64';

  Future<bool> _open(String target) async {
    opened.add(target);
    return canOpen;
  }

  @override
  Future<bool> openLink(Uri address) => _open('$address');

  @override
  Future<bool> openPath(String path) => _open(path);

  @override
  Future<String?> chooseFile({List<String> extensions = const []}) async => choice;

  @override
  Future<String?> chooseFolder() async => choice;
}
