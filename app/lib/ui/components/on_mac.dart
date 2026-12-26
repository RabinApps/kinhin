import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../schema/host_info.dart';
import '../../state/host_controller.dart';

/// Whether the texts can say "Mac", "VM", "Keychain", "Terminal" and "menu bar". Elsewhere the fleet runs in containers,
/// and these have other names.
extension HostOfContext on BuildContext {
  /// Whether the daemon runs on a Mac. Until it says so, whether this app does. For a build method.
  bool get onMac => _isMac(select((HostController host) => host.value?.system));

  /// [onMac] once, for an action.
  bool get isOnMac => _isMac(read<HostController>().value?.system);

  /// Whether the daemon runs on Windows, the only system with Windows containers. For a build method.
  bool get onWindows {
    final system = select((HostController host) => host.value?.system);
    return system == null ? defaultTargetPlatform == TargetPlatform.windows : system == HostSystem.windows;
  }

  static bool _isMac(HostSystem? system) =>
      system == null ? defaultTargetPlatform == TargetPlatform.macOS : system == HostSystem.macos;
}
