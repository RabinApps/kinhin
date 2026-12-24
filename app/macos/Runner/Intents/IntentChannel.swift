import AppIntents
import FlutterMacOS

/// Asks Dart to carry out the App Intents (`lib/desktop/channel_app_intents.dart`). Dart decides, acts and finds the
/// words; nothing of that is here.
final class IntentChannel {
  static let shared = IntentChannel()

  /// How long Dart has to start when the system starts the app for an intent, in seconds.
  private static let startLimit = 20.0

  private var channel: FlutterMethodChannel?
  private var dartIsReady = false

  /// Listens for Dart. Call it before the engine runs.
  func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "kinhin/intents", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] _, result in
      // The only message: Dart answers from now on.
      self?.dartIsReady = true
      result(nil)
    }
    self.channel = channel
  }

  /// The sentence that Dart answers with.
  @available(macOS 13.0, *)
  @MainActor
  func ask(_ method: String, _ arguments: [String: Any] = [:]) async throws -> String {
    guard let text = try await call(method, arguments) as? String else { throw IntentFailure.noAnswer }
    return text
  }

  /// The runner VMs of the fleet right now.
  @available(macOS 13.0, *)
  @MainActor
  func instances() async throws -> [VMEntity] {
    guard let pairs = try await call("instances", [:]) as? [[String]] else { throw IntentFailure.noAnswer }
    return pairs.map { VMEntity(id: $0[0], phase: $0[1]) }
  }

  @available(macOS 13.0, *)
  @MainActor
  private func call(_ method: String, _ arguments: [String: Any]) async throws -> Any? {
    let deadline = Date(timeIntervalSinceNow: Self.startLimit)
    while !dartIsReady {
      guard Date() < deadline else { throw IntentFailure.notStarted }
      try await Task.sleep(nanoseconds: 50_000_000)
    }
    return try await withCheckedThrowingContinuation { continuation in
      channel?.invokeMethod(method, arguments: arguments) { answer in
        if let error = answer as? FlutterError {
          continuation.resume(throwing: IntentFailure(message: "\(error.message ?? error.code)"))
        } else {
          continuation.resume(returning: answer)
        }
      }
    }
  }
}

/// Why an intent did not work, as the system says or shows it. It shows the text of no other kind of error.
@available(macOS 13.0, *)
struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
  static let notStarted = IntentFailure(message: "kinhin did not start in time. Open kinhin and try again.")
  static let noAnswer = IntentFailure(message: "kinhin gave no answer. Open kinhin and try again.")

  let message: LocalizedStringResource

  var localizedStringResource: LocalizedStringResource { message }
}
