import FlutterMacOS
import ServiceManagement

/// The app in the user's login items, for `lib/desktop/mac_login_item.dart`: `state`, and `turn` with whether it should be.
enum LoginItemChannel {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kinhin/login_item", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard #available(macOS 13.0, *) else {
        result(FlutterError(code: "refused", message: "macOS 13", details: nil))
        return
      }
      switch call.method {
      case "state":
        // The names of LoginItemState.
        switch SMAppService.mainApp.status {
        case .enabled: result("on")
        case .requiresApproval: result("needsApproval")
        default: result("off")
        }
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
