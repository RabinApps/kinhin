import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_window.dart';
import '../../desktop/system_services.dart';

/// Decides what happens to the window, for as long as the app runs.
class WindowHost extends StatefulWidget {
  /// Creates the host of [window].
  const WindowHost(this.window, {super.key, required this.child});

  /// The window.
  final AppWindow window;

  /// What is in it.
  final Widget child;

  @override
  State<WindowHost> createState() => _WindowHostState();
}

class _WindowHostState extends State<WindowHost> {
  @override
  void initState() {
    super.initState();
    widget.window.listen(onClose: _close);
  }

  /// A window that the user cannot get back must not hide.
  Future<void> _close() async {
    final comesBack = await context.read<SystemServices>().tray?.isReachable() ?? false;
    comesBack ? widget.window.hide() : widget.window.quit();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
