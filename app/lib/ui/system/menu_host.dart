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

/// Keeps the menus of macOS in the language of the app, also while the window is hidden.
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
  Translations? _words;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final words = context.t;
    if (words == _words) return;
    _words = words;
    widget.menu.show(
      appMenus(words, (
        openSettings: () => _openAt(Section.settings),
        // Accounts is where the steps of the wizard are once it is done.
        openSetup: () => _openAt(Section.accounts),
        openSupport: () {
          widget.window.open();
          unawaited(showSupport(context));
        },
        quit: widget.window.quit,
      )),
    );
  }

  /// Opens the window at [section]. Until setup is done the wizard is the whole window, and leads to the Fleet page.
  void _openAt(Section section) {
    if (context.read<HostController>().value?.setupComplete != false) context.read<ShellModel>().select(section);
    widget.window.open();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
