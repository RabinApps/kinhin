import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:nativeapi/nativeapi.dart' as native;
import 'package:path/path.dart' as path;

import 'tray.dart';

/// The real tray. Every line here calls the system, so no test can run it: it is left out of the coverage gate
/// (coverage-exclusions.json) and holds nothing that could be decided elsewhere.
final class NativeTray implements Tray {
  native.TrayIcon? _icon;

  // The system keeps no reference to these, and an item that Dart collects stops answering.
  native.Menu? _menu;
  List<native.MenuItem> _items = [];

  /// What the menu shows; the items are the rows without the lines, in the same order.
  TrayMenu? _shown;

  TrayMenu? _waiting;
  bool _isOpen = false;
  void Function()? _onOpen;
  void Function({required bool isOpen})? _onMenu;

  @override
  void listen(void Function({required bool isOpen}) onMenu) => _onMenu = onMenu;

  @override
  void show(TrayMenu menu) {
    // On Linux the library does not tell the panel that a row changed: the panel would show the old words, and a click
    // would do what the new ones say.
    if (_shown case final shown? when !Platform.isLinux && menu.hasShapeOf(shown)) {
      _change(menu);
      return;
    }
    // A menu that is replaced under the pointer closes, or picks the wrong row.
    if (_isOpen) {
      _waiting = menu;
      return;
    }
    _onOpen = menu.onOpen;
    final icon = _icon ??= _create();
    if (icon == null) return;
    final items = <native.MenuItem>[];
    final content = _build(menu.entries, items);
    content.addListener((event) {
      if (event is native.MenuOpenedEvent) {
        _isOpen = true;
        _onMenu?.call(isOpen: true);
      }
      if (event is native.MenuClosedEvent) {
        _isOpen = false;
        _onMenu?.call(isOpen: false);
        final waiting = _waiting;
        _waiting = null;
        // After the click that closed it has been handled.
        if (waiting != null) Timer.run(() => show(waiting));
      }
    });
    icon.setContextMenu(content);
    _name(icon, menu);
    _menu?.dispose();
    for (final item in _items) {
      item.dispose();
    }
    _menu = content;
    _items = items;
    _shown = menu;
  }

  /// Says in the rows that are there what [menu] says, also while the menu is open.
  void _change(TrayMenu menu) {
    _waiting = null;
    _onOpen = menu.onOpen;
    _shown = menu;
    _name(_icon!, menu);
    for (final (index, row) in _said(menu).indexed) {
      final item = _items[index];
      switch (row) {
        case TrayAction(:final text, :final onChosen):
          item
            ..label = text
            ..isEnabled = onChosen != null;
        case TraySubmenu(:final text):
          item.label = text;
        case TraySeparator():
      }
    }
  }

  static List<TrayEntry> _said(TrayMenu menu) => menu.rows.where((row) => row is! TraySeparator).toList();

  void _name(native.TrayIcon icon, TrayMenu menu) {
    if (Platform.isMacOS) icon.setTitle(menu.title);
    icon.setTooltip(menu.label);
  }

  native.TrayIcon? _create() {
    final icon = native.TrayIcon.create();
    if (icon == null) return null;
    icon.icon = _image(_asset(Platform.isMacOS ? 'tray-template.png' : 'tray.png'));
    icon.isIconTemplate = Platform.isMacOS;
    if (Platform.isMacOS) icon.iconSize = const native.Size(width: 18, height: 18);
    // On Windows a click opens the app and a right click its menu. Elsewhere any click opens the menu.
    icon.setContextMenuTrigger(
      Platform.isWindows ? native.ContextMenuTrigger.rightClicked : native.ContextMenuTrigger.clicked,
    );
    icon.addListener((event) {
      if (Platform.isWindows && event is native.TrayIconClickedEvent) _onOpen?.call();
    });
    icon.setVisible(true);
    return icon;
  }

  /// On Windows an image from a file keeps the file locked while the app runs, and an upgrade then leaves a copy of it behind.
  native.Image? _image(String file) => Platform.isWindows
      ? native.Image.fromBase64(base64Encode(File(file).readAsBytesSync()))
      : native.Image.fromFile(file);

  native.Menu _build(List<TrayEntry> entries, List<native.MenuItem> items) {
    final menu = native.Menu.create()!;
    for (final entry in entries) {
      switch (entry) {
        case TraySeparator():
          menu.addSeparator();
        case TrayAction(:final text, :final onChosen, :final shortcut):
          final place = items.length;
          final item = native.MenuItem.createWithLabelAndType(text, native.MenuItemType.normal)!;
          item.isEnabled = onChosen != null;
          if (Platform.isMacOS && shortcut != null) {
            item.accelerator = native.KeyboardAccelerator(modifiers: native.ModifierKey.meta, key: shortcut);
          }
          item.addListener((event) {
            if (event is! native.MenuItemClickedEvent) return;
            // Not the row it was made for: what it does may have changed since.
            if (_said(_shown!)[place] case TrayAction(:final onChosen)) onChosen?.call();
          });
          menu.addItem(item);
          items.add(item);
        case TraySubmenu(:final text, :final entries):
          final item = native.MenuItem.createWithLabelAndType(text, native.MenuItemType.submenu)!;
          // Before its own rows, as in TrayMenu.rows.
          items.add(item);
          item.submenu = _build(entries, items);
          menu.addItem(item);
      }
    }
    return menu;
  }

  @override
  void remove() {
    _icon?.dispose();
    _icon = null;
    _shown = null;
    _waiting = null;
    _isOpen = false;
  }

  /// On Linux nothing shows the item without a panel that hosts such items, as on GNOME without its extension.
  @override
  Future<bool> isReachable() async {
    if (!Platform.isLinux) return true;
    final bus = DBusClient.session();
    try {
      return await bus.nameHasOwner('org.kde.StatusNotifierWatcher');
    } finally {
      await bus.close();
    }
  }

  /// The file of an icon in the built app.
  String _asset(String name) {
    final folder = path.dirname(Platform.resolvedExecutable);
    final assets = Platform.isMacOS
        ? path.join(path.dirname(folder), 'Frameworks', 'App.framework', 'Resources', 'flutter_assets')
        : path.join(folder, 'data', 'flutter_assets');
    return path.join(assets, 'assets', 'icons', name);
  }
}
