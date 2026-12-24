import FlutterMacOS
import Foundation

/// What the SwiftUI app stored in its preferences, for `lib/desktop/channel_old_preferences.dart`. It only reads them.
enum OldPreferencesChannel {
  /// The SwiftUI app's bundle id, which names its preferences whatever the id of this app is.
  private static let domain = "com.RabinApps.kinhin"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kinhin/old_preferences", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "read" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let mode = CFPreferencesCopyAppValue("kinhin.launchMode" as CFString, domain as CFString)
      let isOn = CFPreferencesGetAppBooleanValue("kinhin.autoStartFleet" as CFString, domain as CFString, nil)
      let isMigrated = CFPreferencesGetAppBooleanValue("kinhin.autoStartMigrated" as CFString, domain as CFString, nil)
      result(["launchMode": mode as? String as Any, "autoStartFleet": isOn, "autoStartMigrated": isMigrated])
    }
  }
}
