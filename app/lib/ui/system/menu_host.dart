import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/app_menu.dart';
import '../../desktop/app_window.dart';
import '../../i18n/translations.g.dart';
import '../../state/host_controller.dart';
import '../../state/shell_model.dart';
import '../sheets/support_sheet.dart';
import 'app_menus.dart';

/// Keeps the menus of macOS in step with setup and the language, also while the window is hidden.
class MenuHost extends StatefulWidget {
  /// Creates the host.
  const MenuHost(this.menu, {super.key, required this.window, required this.child});

  /// The menus.
  final AppMenu menu;

  /// The window that their rows open.
  final AppWindow window;

  /// What is in the window.
  final Widget child;

  @override
  State<MenuHost> createState() => _MenuHostState();
}

class _MenuHostState extends State<MenuHost> {
  late final HostController _host = context.read<HostController>();
  late Translations _words;
  (Translations, bool)? _shown;

  @override
  void initState() {
    super.initState();
    _host.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _words = context.t;
    _update();
  }

  void _update() {
    final needsSetup = _host.value?.setupComplete == false;
    if (_shown == (_words, needsSetup)) return;
    _shown = (_words, needsSetup);
    widget.menu.show(
      appMenus(
        _words,
        needsSetup: needsSetup,
        actions: (
          openSettings: () {
            context.read<ShellModel>().select(Section.settings);
            widget.window.open();
          },
          // The wizard is the whole window until setup is done.
          openSetup: widget.window.open,
          openSupport: () {
            widget.window.open();
            unawaited(showSupport(context));
          },
          quit: widget.window.quit,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _host.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
