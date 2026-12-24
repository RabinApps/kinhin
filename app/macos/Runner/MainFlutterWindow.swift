import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // The minimum is set here, not from Dart, so it holds before the first frame
    // (docs/plans/rust-flutter/flutter-design.md, "Window size").
    self.minSize = NSSize(width: 350, height: 500)
    let room = self.screen?.visibleFrame.size ?? NSSize(width: 1000, height: 680)
    let size = NSSize(
      width: max(self.minSize.width, min(1000, room.width)),
      height: max(self.minSize.height, min(680, room.height)))
    self.setFrame(NSRect(origin: self.frame.origin, size: size), display: true)
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    LoginItemChannel.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
