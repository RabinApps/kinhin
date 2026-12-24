import 'package:flutter/services.dart';

import 'old_preferences.dart';

/// The SwiftUI app's `UserDefaults`, which `macos/Runner/OldPreferencesChannel.swift` reads.
final class ChannelOldPreferences implements OldPreferences {
  /// Creates the reader.
  const ChannelOldPreferences();

  /// To the runner.
  static const channel = MethodChannel('kinhin/old_preferences');

  @override
  Future<String?> launchMode() async => (await _read())['launchMode'] as String?;

  @override
  Future<({bool isOn, bool isMoved})> autostart() async {
    final values = await _read();
    return (isOn: values['autoStartFleet'] == true, isMoved: values['autoStartMigrated'] == true);
  }

  static Future<Map<String, Object?>> _read() async => await channel.invokeMapMethod('read') ?? const {};
}
