import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  /// How long Dart has to take charge of the window, in seconds.
  private static let fallbackDelay = 10.0

  private var appMenu: AppMenu?
  /// To and from lib/desktop/native_window.dart.
  private var channel: FlutterMethodChannel?
  private var dartIsInCharge = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Dart puts the window where the user left it.
    self.isRestorable = false
    // The minimum is set here, not from Dart, so it holds before the first frame
    // (docs/plans/rust-flutter/flutter-design.md, "Window size").
    self.minSize = NSSize(width: 350, height: 500)
    let room = self.screen?.visibleFrame.size ?? NSSize(width: 1000, height: 680)
    let size = NSSize(
      width: max(self.minSize.width, min(1000, room.width)),
      height: max(self.minSize.height, min(680, room.height)))
    self.setFrame(NSRect(origin: self.frame.origin, size: size), display: true)
    self.center()

    let engine = flutterViewController.engine
    RegisterGeneratedPlugins(registry: flutterViewController)
    LoginItemChannel.register(with: flutterViewController.engine.binaryMessenger)
    IntentChannel.shared.register(with: engine.binaryMessenger)
    UpdaterChannel.register(with: engine.binaryMessenger)
    OldPreferencesChannel.register(with: engine.binaryMessenger)
    appMenu = AppMenu(messenger: engine.binaryMessenger)
    let channel = FlutterMethodChannel(name: "kinhin/window", binaryMessenger: engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] _, result in
      // The only message: Dart places the window and then shows it, or leaves it hidden behind the menu bar.
      self?.dartIsInCharge = true
      result(nil)
    }
    self.channel = channel

    // The window is not visible at launch (MainMenu.xib), and the view controller would start the engine only when its
    // view appears.
    _ = engine.run(withEntrypoint: nil)

    // If Dart failed before it took charge, a window without content is better than a program that nobody sees.
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.fallbackDelay) { [weak self] in
      guard let self, !self.dartIsInCharge else { return }
      NSApp.setActivationPolicy(.regular)
      self.makeKeyAndOrderFront(nil)
    }

    super.awakeFromNib()
  }

  /// Brings the hidden window back, through Dart, which keeps track of it.
  func reopen() {
    if dartIsInCharge {
      channel?.invokeMethod("open", arguments: nil)
    } else {
      makeKeyAndOrderFront(nil)
    }
  }
}
