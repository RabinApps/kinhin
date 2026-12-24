import Cocoa
import FlutterMacOS

/// Builds the menu bar from what Dart sends (lib/desktop/channel_app_menu.dart) and tells Dart which row was chosen.
/// Until the first message the menu of MainMenu.xib is there.
final class AppMenu: NSObject {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "kinhin/menu", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.show(call.arguments as? [[String: Any]] ?? [])
      result(nil)
    }
  }

  /// What macOS does for each `SystemCommand` of lib/desktop/app_menu.dart. The first object that can answer it does.
  private static let actions: [String: Selector] = [
    "about": #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
    "hide": #selector(NSApplication.hide(_:)),
    "hideOthers": #selector(NSApplication.hideOtherApplications(_:)),
    "showAll": #selector(NSApplication.unhideAllApplications(_:)),
    "undo": Selector(("undo:")),
    "redo": Selector(("redo:")),
    "cut": #selector(NSText.cut(_:)),
    "copy": #selector(NSText.copy(_:)),
    "paste": #selector(NSText.paste(_:)),
    "selectAll": #selector(NSText.selectAll(_:)),
    "minimize": #selector(NSWindow.performMiniaturize(_:)),
    "close": #selector(NSWindow.performClose(_:)),
  ]

  private func show(_ sections: [[String: Any]]) {
    let main = NSMenu()
    for section in sections {
      let title = section["title"] as? String ?? ""
      let menu = NSMenu(title: title)
      for entry in section["entries"] as? [Any] ?? [] {
        // A line arrives as null.
        guard let row = entry as? [String: Any] else {
          menu.addItem(.separator())
          continue
        }
        menu.addItem(item(for: row))
      }
      let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      holder.submenu = menu
      main.addItem(holder)
      switch section["role"] as? String {
      case "window": NSApp.windowsMenu = menu
      case "help": NSApp.helpMenu = menu
      default: break
      }
    }
    NSApp.mainMenu = main
  }

  private func item(for row: [String: Any]) -> NSMenuItem {
    let item = NSMenuItem(
      title: row["text"] as? String ?? "",
      action: (row["command"] as? String).flatMap { Self.actions[$0] },
      keyEquivalent: row["shortcut"] as? String ?? "")
    var modifiers: NSEvent.ModifierFlags = [.command]
    if row["option"] as? Bool == true { modifiers.insert(.option) }
    if row["shift"] as? Bool == true { modifiers.insert(.shift) }
    item.keyEquivalentModifierMask = modifiers
    if let action = row["action"] as? Int {
      item.tag = action
      item.target = self
      item.action = #selector(choose(_:))
    }
    return item
  }

  @objc private func choose(_ item: NSMenuItem) {
    channel.invokeMethod("chosen", arguments: item.tag)
  }
}
