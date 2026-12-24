import 'dart:ffi';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'desktop.dart';

/// The real desktop.
final class SystemDesktop implements Desktop {
  /// Creates it.
  const SystemDesktop();

  @override
  Future<bool> openLink(Uri address) => _open(address);

  @override
  Future<bool> openPath(String path) => _open(Uri.file(path));

  Future<bool> _open(Uri target) async {
    try {
      // GTK asks the other app in the background and says yes at once, also where there is none for the target.
      if (defaultTargetPlatform == TargetPlatform.linux && !await canLaunchUrl(target)) return false;
      return await launchUrl(target);
    } on PlatformException {
      return false;
    }
  }

  @override
  String get architecture => '${Abi.current()}'.endsWith('arm64') ? 'arm64' : 'amd64';

  @override
  Future<String?> chooseFile({List<String> extensions = const []}) async {
    final file = await openFile(
      acceptedTypeGroups: [
        // The dialog of Linux and Windows shows the label.
        if (extensions.isNotEmpty)
          XTypeGroup(label: extensions.map((it) => '*.$it').join(', '), extensions: extensions),
      ],
    );
    return file?.path;
  }

  @override
  Future<String?> chooseFolder() => getDirectoryPath();
}
