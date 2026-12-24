import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:nativeapi/nativeapi.dart' as native;
import 'package:path/path.dart' as path;

import 'tray.dart';

/// The real tray. Every line here calls the system, so no test can run it: it is left out of the coverage gate
/// (coverage-exclusions.json) and holds nothing that could be decided elsewhere.
final class NativeTray implements Tray {
  native.TrayIcon? _icon;
  native.Window? _window;

  // The system keeps no reference to these, and an item that Dart collects stops answering.
  native.Menu? _menu;
  List<native.MenuItem> _items = [];

  TrayMenu? _waiting;
  bool _isOpen = false;

  @override
  void show(TrayMenu menu) {
    // A menu that changes under the pointer closes, or picks the wrong row.
    if (_isOpen) {
      _waiting = menu;
      return;
    }
    final icon = _icon ??= _create();
    if (icon == null) return;
    final items = <native.MenuItem>[];
    final content = _build(menu.entries, items);
    content.addListener((event) {
      if (event is native.MenuOpenedEvent) _isOpen = true;
      if (event is native.MenuClosedEvent) {
        _isOpen = false;
        final waiting = _waiting;
        _waiting = null;
        // After the click that closed it has been handled.
        if (waiting != null) Timer.run(() => show(waiting));
      }
    });
    icon.setContextMenu(content);
    if (Platform.isMacOS) icon.setTitle(menu.title);
    icon.setTooltip(menu.label);
    _menu?.dispose();
    for (final item in _items) {
      item.dispose();
    }
    _menu = content;
    _items = items;
  }

  native.TrayIcon? _create() {
    // First, because on Windows the item brings a hidden window of its own. Only the window's own listener is asked before
    // it closes.
    final window = _window = native.WindowManager.instance.getCurrent();
    final icon = native.TrayIcon.create();
    if (icon == null) return null;
    icon.icon = native.Image.fromFile(_asset(Platform.isMacOS ? 'tray-template.png' : 'tray.png'));
    icon.isIconTemplate = Platform.isMacOS;
    if (Platform.isMacOS) icon.iconSize = const native.Size(width: 18, height: 18);
    // On Windows a click opens the app and a right click its menu. Elsewhere any click opens the menu.
    icon.setContextMenuTrigger(
      Platform.isWindows ? native.ContextMenuTrigger.rightClicked : native.ContextMenuTrigger.clicked,
    );
    icon.addListener((event) {
      if (Platform.isWindows && event is native.TrayIconClickedEvent) openWindow();
    });
    icon.setVisible(true);
    window?.addListener((event) async {
      if (event is! native.WindowCloseRequestedEvent) return;
      final decision = event.request.defer();
      final stays = await _isReachable();
      if (stays) {
        decision?.cancel();
        window.hide();
      } else {
        decision?.accept();
        quit();
      }
    });
    return icon;
  }

  native.Menu _build(List<TrayEntry> entries, List<native.MenuItem> items) {
    final menu = native.Menu.create()!;
    for (final entry in entries) {
      switch (entry) {
        case TraySeparator():
          menu.addSeparator();
        case TrayAction(:final text, :final onChosen, :final shortcut):
          final item = native.MenuItem.createWithLabelAndType(text, native.MenuItemType.normal)!;
          item.isEnabled = onChosen != null;
          if (Platform.isMacOS && shortcut != null) {
            item.accelerator = native.KeyboardAccelerator(modifiers: native.ModifierKey.meta, key: shortcut);
          }
          item.addListener((event) {
            if (event is native.MenuItemClickedEvent) onChosen?.call();
          });
          menu.addItem(item);
          items.add(item);
        case TraySubmenu(:final text, :final entries):
          final item = native.MenuItem.createWithLabelAndType(text, native.MenuItemType.submenu)!;
          item.submenu = _build(entries, items);
          menu.addItem(item);
          items.add(item);
      }
    }
    return menu;
  }

  /// Whether the user can get the window back after it hides. On Linux nothing shows the item without a panel that hosts
  /// such items, as on GNOME without its extension.
  Future<bool> _isReachable() async {
    if (!Platform.isLinux) return true;
    final bus = DBusClient.session();
    try {
      return await bus.nameHasOwner('org.kde.StatusNotifierWatcher');
    } on Exception {
      return false;
    } finally {
      await bus.close();
    }
  }

  @override
  void openWindow() {
    _window
      ?..show()
      ..focus();
  }

  @override
  void quit() => native.Application.instance.quit(0);

  /// The file of an icon in the built app.
  String _asset(String name) {
    final folder = path.dirname(Platform.resolvedExecutable);
    final assets = Platform.isMacOS
        ? path.join(path.dirname(folder), 'Frameworks', 'App.framework', 'Resources', 'flutter_assets')
        : path.join(folder, 'data', 'flutter_assets');
    return path.join(assets, 'assets', 'icons', name);
  }
}
