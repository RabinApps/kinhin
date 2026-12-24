import FlutterMacOS
import ServiceManagement

/// The app in the user's login items, for `lib/desktop/mac_login_item.dart`: `isOn`, and `turn` with whether it should be.
enum LoginItemChannel {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kinhin/login_item", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard #available(macOS 13.0, *) else {
        result(FlutterError(code: "refused", message: "macOS 13", details: nil))
        return
      }
      switch call.method {
      case "isOn":
        // An app that waits for the user's approval is on the list too.
        let status = SMAppService.mainApp.status
        result(status == .enabled || status == .requiresApproval)
      case "turn":
        result(turn(on: call.arguments as? Bool ?? false))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Registers or removes the app. Answers what went wrong, or nil.
  @available(macOS 13.0, *)
  private static func turn(on: Bool) -> FlutterError? {
    let service = SMAppService.mainApp
    var refusal: Error?
    do {
      if on, service.status != .enabled {
        try service.register()
      } else if !on, service.status == .enabled || service.status == .requiresApproval {
        try service.unregister()
      }
    } catch {
      refusal = error
    }
    // An app that the user switched off in System Settings fails to register until they approve it.
    if on, service.status == .requiresApproval {
      return FlutterError(code: "needsApproval", message: nil, details: nil)
    }
    return refusal.map { FlutterError(code: "refused", message: $0.localizedDescription, details: nil) }
  }
}
