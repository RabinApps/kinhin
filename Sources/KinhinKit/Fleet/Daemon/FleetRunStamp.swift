import Foundation

/// Left on disk while an engine runs a fleet, holding this boot's id. A daemon respawned after a crash finds it and
/// takes the fleet back even with `autostart: false`, so no VM is left running unmanaged.
struct FleetRunStamp: Sendable {
    var url: URL = Paths.appSupport.appendingPathComponent("fleet-running")
    var bootID: @Sendable () -> String? = Self.currentBootID

    func mark() {
        do {
            try Data((bootID() ?? "").utf8).write(to: url, options: .atomic)
        } catch {
            Log.warn("engine", "could not record that the fleet is running: \(error.localizedDescription)")
        }
    }

    func clear() {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Log.warn("engine", "could not record that the fleet stopped: \(error.localizedDescription)")
        }
    }

    /// Whether a fleet was running earlier in this boot and was never stopped.
    var ranThisBoot: Bool {
        // No stamp, or an unreadable one, reads as "not running": the daemon then follows `autostart:`.
        guard let boot = bootID(), let stamped = try? String(contentsOf: url, encoding: .utf8) else { return false }
        return stamped == boot
    }

    static let currentBootID: @Sendable () -> String? = {
        #if os(Linux)
            // Without a boot id no stamp matches, and `autostart:` alone decides.
            return (try? String(contentsOfFile: "/proc/sys/kernel/random/boot_id", encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        #else
            var size = 0
            guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 1 else { return nil }
            var buffer = [UInt8](repeating: 0, count: size)
            guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else { return nil }
            return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        #endif
    }
}
