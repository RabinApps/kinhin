import 'package:file_selector/file_selector.dart';
import 'package:url_launcher/url_launcher.dart';

import 'desktop.dart';

/// The real desktop.
final class SystemDesktop implements Desktop {
  /// Creates it.
  const SystemDesktop();

  @override
  Future<bool> openLink(Uri address) => launchUrl(address);

  @override
  Future<bool> openPath(String path) => launchUrl(Uri.file(path));

  @override
  Future<String?> chooseFile({List<String> extensions = const []}) async {
    final file = await openFile(acceptedTypeGroups: [if (extensions.isNotEmpty) XTypeGroup(extensions: extensions)]);
    return file?.path;
  }

  @override
  Future<String?> chooseFolder() => getDirectoryPath();
}
