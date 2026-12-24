import 'dart:async';

import 'package:flutter/services.dart';

import 'app_intents.dart';

/// The App Intents of macOS, which are in the runner (`macos/Runner/Intents/`).
final class ChannelAppIntents implements AppIntents {
  /// Creates it.
  const ChannelAppIntents();

  /// To and from the runner.
  static const channel = MethodChannel('kinhin/intents');

  @override
  void connect(IntentActions actions) {
    channel.setMethodCallHandler((call) async {
      try {
        return await _answer(actions, call);
      } on IntentFailed catch (failure) {
        throw PlatformException(code: 'failed', message: failure.message);
      }
    });
    // The runner holds back what the system asked while the app started.
    unawaited(channel.invokeMethod<void>('ready'));
  }

  static Future<Object> _answer(IntentActions actions, MethodCall call) {
    final arguments = call.arguments as Map<Object?, Object?>? ?? const {};
    final id = arguments['id'] as String?;
    return switch (call.method) {
      'status' => actions.status(),
      'start' => actions.start(),
      'stop' => actions.stop(),
      'pause' => actions.pause(),
      'resume' => actions.resume(),
      'doctor' => actions.doctor(),
      'delete' => actions.deleteInstance(id, pauseFirst: arguments['pauseFirst']! as bool),
      'diagnose' => actions.diagnoseInstance(id),
      'autoResume' => actions.setAutoResume(on: arguments['on']! as bool),
      // A list, because the order counts.
      'instances' => _pairs(actions.instances()),
      _ => throw MissingPluginException('${call.method} is not an intent'),
    };
  }

  static Future<List<List<String>>> _pairs(Future<Map<String, String>> instances) async => [
    for (final MapEntry(:key, :value) in (await instances).entries) [key, value],
  ];
}
