import FlutterMacOS
import Sparkle

/// Sparkle, for `lib/desktop/channel_updater.dart`: `start` begins its daily checks, `check` checks now. It tells what a
/// check did: `found` a version, or `none`, and then `finished`. The prompt, the installation and the relaunch are
/// Sparkle's own.
@MainActor
final class UpdaterChannel: NSObject, SPUUpdaterDelegate {
  private let channel: FlutterMethodChannel
  private lazy var controller = SPUStandardUpdaterController(
    startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
  private var isStarted = false

  /// The channel keeps the object alive: Sparkle holds its delegate weakly.
  nonisolated static func register(with messenger: FlutterBinaryMessenger) {
    MainActor.assumeIsolated { UpdaterChannel(messenger: messenger).listen() }
  }

  private init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "kinhin/updates", binaryMessenger: messenger)
    super.init()
  }

  private func listen() {
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "start": result(self.start())
      case "check": result(self.check())
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Without a key there is nothing to verify a release with, as in a development build: Sparkle would only complain.
  private func start() -> [String: Any?] {
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
    guard !key.isEmpty else { return ["canUpdate": false] }
    if !isStarted {
      isStarted = true
      controller.startUpdater()
    }
    return ["canUpdate": true, "lastChecked": lastChecked]
  }

  /// Sparkle ignores a check that it cannot start, and tells nothing about it.
  private func check() -> Bool {
    guard isStarted, controller.updater.canCheckForUpdates else { return false }
    controller.checkForUpdates(nil)
    return true
  }

  /// In milliseconds since 1970.
  private var lastChecked: Int? {
    controller.updater.lastUpdateCheckDate.map { Int($0.timeIntervalSince1970 * 1000) }
  }

  // MARK: - SPUUpdaterDelegate

  /// A feed to try an update with. Nil: the one in Info.plist.
  func feedURLString(for updater: SPUUpdater) -> String? {
    let feed = ProcessInfo.processInfo.environment["KINHIN_UPDATE_FEED"]?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return feed?.isEmpty == false ? feed : nil
  }

  func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
    channel.invokeMethod("found", arguments: item.displayVersionString)
  }

  func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
    channel.invokeMethod("none", arguments: nil)
  }

  func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
    let failure = error.map { $0 as NSError }
    channel.invokeMethod(
      "finished",
      arguments: [
        "message": failure?.localizedDescription, "domain": failure?.domain, "code": failure?.code,
        "lastChecked": lastChecked,
      ] as [String: Any?])
  }
}
