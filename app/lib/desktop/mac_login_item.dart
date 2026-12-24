import 'package:flutter/services.dart';

import 'login_item.dart';

/// The login items of macOS, which `macos/Runner/LoginItemChannel.swift` reads and changes. nativeapi has them too, but
/// says neither that the user must still allow the app nor why the system refused.
final class MacLoginItem implements LoginItem {
  /// Creates the list.
  const MacLoginItem({required this.isSupported});

  static const _channel = MethodChannel('kinhin/login_item');

  @override
  final bool isSupported;

  @override
  Future<LoginItemState> state() async =>
      LoginItemState.values.asNameMap()[await _channel.invokeMethod<String>('state')] ?? LoginItemState.off;

  @override
  Future<void> turn({required bool on}) async {
    try {
      await _channel.invokeMethod<void>('turn', on);
    } on PlatformException catch (error) {
      throw error.code == 'needsApproval'
          ? const LoginItemNeedsApproval()
          : LoginItemRefused(error.message ?? error.code);
    }
  }
}
