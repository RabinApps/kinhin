import 'package:flutter/services.dart';

import 'old_preferences.dart';

/// The SwiftUI app's `UserDefaults`, which `macos/Runner/OldPreferencesChannel.swift` reads.
final class ChannelOldPreferences implements OldPreferences {
  /// Creates the reader.
  const ChannelOldPreferences();

  /// To the runner.
  static const channel = MethodChannel('kinhin/old_preferences');

  @override
  Future<String?> launchMode() async =>
      (await channel.invokeMapMethod<String, Object?>('read'))?['launchMode'] as String?;
}
