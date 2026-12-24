import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_window.dart';
import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../../state/failure_record.dart';
import '../../state/logs_controller.dart';
import '../components/app_dialog.dart';

/// Notes in [record] every error that nothing in the app handled. Flutter still reports them as before.
void watchFailures(FailureRecord record) {
  final report = FlutterError.onError;
  FlutterError.onError = (details) {
    record.note(details.exception, details.stack);
    report?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, trace) {
    record.note(error, trace);
    // Not handled: the system's log should have it too.
    return false;
  };
}

/// Tells the user, once at the start, that the last run of the app failed.
class FailureHost extends StatefulWidget {
  /// Creates the host.
  const FailureHost({super.key, required this.window, required this.child});

  /// The window that the alert needs.
  final AppWindow window;

  /// What is in the window.
  final Widget child;

  @override
  State<FailureHost> createState() => _FailureHostState();
}

class _FailureHostState extends State<FailureHost> {
  @override
  void initState() {
    super.initState();
    final reason = context.read<FailureRecord>().last;
    if (reason != null) Timer.run(() => unawaited(_tell(reason)));
  }

  Future<void> _tell(String reason) async {
    if (!mounted) return;
    String folder;
    try {
      folder = await context.read<LogsController>().folder();
    } on RpcFailure {
      folder = _macFolder;
    }
    if (!mounted) return;
    widget.window.open();
    final t = context.t.system.failure;
    // The text is the Swift app's, and names the folder of the Mac.
    final message = t.message(reason: reason).replaceFirst(_macFolder, folder);
    await showFailure(context, title: t.title, message: message);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

const _macFolder = '~/Library/Application Support/Kinhin/logs/';
