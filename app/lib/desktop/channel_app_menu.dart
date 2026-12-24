import 'dart:async';

import 'package:flutter/services.dart';

import 'app_menu.dart';

/// The menus that the runner of macOS builds (`macos/Runner/AppMenu.swift`).
final class ChannelAppMenu implements AppMenu {
  /// Creates the menus, and listens to their rows.
  ChannelAppMenu() {
    channel.setMethodCallHandler((call) async => _actions[call.arguments as int]());
  }

  /// To and from the runner.
  static const channel = MethodChannel('kinhin/menu');

  /// What the rows do that the app answers. The runner knows them by their place in this list.
  List<void Function()> _actions = const [];

  @override
  void show(List<AppMenuSection> sections) {
    final actions = <void Function()>[];
    final message = [
      for (final section in sections)
        {
          'title': section.title,
          'role': section.role?.name,
          'entries': [for (final entry in section.entries) _encode(entry, actions)],
        },
    ];
    _actions = actions;
    unawaited(channel.invokeMethod<void>('show', message));
  }

  /// A line is null.
  static Map<String, Object?>? _encode(AppMenuEntry entry, List<void Function()> actions) {
    if (entry is! AppMenuRow) return null;
    int? action;
    if (entry.onChosen case final onChosen?) {
      action = actions.length;
      actions.add(onChosen);
    }
    return {
      'text': entry.text,
      'action': action,
      'command': entry.command?.name,
      'shortcut': entry.shortcut,
      'option': entry.withOption,
      'shift': entry.withShift,
    };
  }
}
