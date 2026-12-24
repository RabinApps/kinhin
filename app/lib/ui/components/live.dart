import 'package:material_ui/material_ui.dart';

import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../../state/live_controller.dart';
import '../theme/colors.dart';
import '../theme/width_class.dart';
import '../words/common_words.dart';
import 'app_banner.dart';

/// Keeps [controllers] fresh while [child] is on screen and the window is in view, and lets them rest otherwise.
class WhileShown extends StatefulWidget {
  /// Creates the watcher.
  const WhileShown({super.key, required this.controllers, required this.child});

  /// What the child shows. They are the same objects for as long as this widget lives.
  final List<LiveController<Object>> controllers;

  /// The page, or a part of it.
  final Widget child;

  @override
  State<WhileShown> createState() => _WhileShownState();
}

class _WhileShownState extends State<WhileShown> {
  late final AppLifecycleListener _listener = AppLifecycleListener(onShow: _start, onHide: _stop);

  bool _polling = false;

  void _start() {
    if (_polling) return;
    _polling = true;
    for (final controller in widget.controllers) {
      controller.startPolling();
    }
  }

  void _stop() {
    if (!_polling) return;
    _polling = false;
    for (final controller in widget.controllers) {
      controller.stopPolling();
    }
  }

  @override
  void initState() {
    super.initState();
    _listener;
    _start();
  }

  @override
  void dispose() {
    _listener.dispose();
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What a page says about its connection: nothing when all is well; that it is connecting; that the daemon does not
/// answer; or that the daemon is too old for this page, or for a part of it. The first of [controllers] with something to say speaks.
List<Widget> connectionBanners(
  BuildContext context,
  List<LiveController<Object>> controllers, {
  required WidthClass widthClass,
}) {
  final t = context.t;
  final colors = context.colors;
  final failures = [for (final controller in controllers) ?controller.failure];
  List<Widget> tooOld() => [AppBanner(t.shell.updateDaemon, widthClass: widthClass, color: colors.warn)];
  return switch (failures) {
    [DaemonTooOld(), ...] => tooOld(),
    [final failure, ...] => [
      AppBanner(
        t.shell.notResponding(reason: t.failureReason(failure)),
        widthClass: widthClass,
        color: colors.error,
      ),
    ],
    [] when controllers.any((controller) => controller.answersInPart) => tooOld(),
    [] when controllers.any((controller) => controller.value == null) => [
      Text(t.shell.connecting, style: Theme.of(context).textTheme.bodySmall),
    ],
    [] => const [],
  };
}
