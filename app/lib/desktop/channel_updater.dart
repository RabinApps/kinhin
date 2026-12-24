import 'package:flutter/services.dart';

import 'updater.dart';

/// Sparkle, which the runner of macOS holds (`macos/Runner/UpdaterChannel.swift`).
final class ChannelUpdater implements Updater {
  /// Creates the updater.
  const ChannelUpdater();

  /// To and from the runner.
  static const channel = MethodChannel('kinhin/updates');

  /// Sparkle's `SUNoUpdateError` and `SUInstallationCanceledError` (SUErrors.h). It reports them as errors, but nothing
  /// went wrong.
  static const _harmless = {1001, 4007};

  @override
  void listen({
    required void Function(String version) onFound,
    required void Function() onNone,
    required void Function({String? failure, DateTime? lastChecked}) onFinished,
  }) => channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'found':
        onFound(call.arguments as String);
      case 'none':
        onNone();
      case 'finished':
        final result = call.arguments as Map<Object?, Object?>;
        onFinished(failure: _failure(result), lastChecked: _time(result['lastChecked']));
      default:
        throw MissingPluginException(call.method);
    }
  });

  @override
  Future<UpdaterStart> start() async {
    final answer = (await channel.invokeMapMethod<String, Object?>('start'))!;
    return UpdaterStart(canUpdate: answer['canUpdate']! as bool, lastChecked: _time(answer['lastChecked']));
  }

  @override
  Future<bool> check() async => (await channel.invokeMethod<bool>('check'))!;

  static String? _failure(Map<Object?, Object?> result) =>
      result['domain'] == 'SUSparkleErrorDomain' && _harmless.contains(result['code'])
      ? null
      : result['message'] as String?;

  static DateTime? _time(Object? milliseconds) =>
      milliseconds == null ? null : DateTime.fromMillisecondsSinceEpoch(milliseconds as int);
}
