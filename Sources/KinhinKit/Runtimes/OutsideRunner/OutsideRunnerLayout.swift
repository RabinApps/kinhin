import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

/// The files of one outside runner's directory. The sandboxed runner may write `work` and `temporary` only, and may not
/// read the spec, the state or either log. Everything a guest or the runner can write is on the instance's own disk,
/// mounted at `volume` (`OutsideRunnerVolume`).
struct OutsideRunnerLayout: Sendable, Equatable {
    /// `realpath`ed: Seatbelt compares resolved paths.
    let root: URL

    var spec: URL { root.appendingPathComponent("spec.json") }
    /// Which process is the helper, and since when its runner is up.
    var state: URL { root.appendingPathComponent("state.json") }
    /// Present once `stop` was asked; a helper that finds it ends before it does anything.
    var stopped: URL { root.appendingPathComponent("stopped") }
    var lock: URL { root.appendingPathComponent("lock") }
    var helperLog: URL { root.appendingPathComponent("helper.log") }
    var profile: URL { root.appendingPathComponent("runner.sb") }
    var logback: URL { root.appendingPathComponent("logback.xml") }
    /// Where the instance's disk is mounted; `image` is that disk.
    var volume: URL { root.appendingPathComponent("disk", isDirectory: true) }
    var image: URL { root.appendingPathComponent("disk.sparseimage") }
    var work: URL { volume.appendingPathComponent("work", isDirectory: true) }
    var temporary: URL { volume.appendingPathComponent("tmp", isDirectory: true) }
    /// Empty, and not writable by the runner.
    var home: URL { root.appendingPathComponent("home", isDirectory: true) }
    var shims: URL { root.appendingPathComponent("shims", isDirectory: true) }
    var control: URL { root.appendingPathComponent("control", isDirectory: true) }
    var socket: URL { control.appendingPathComponent("broker") }
    /// A FIFO Java reads its secret from; gone once it has.
    var secretArguments: URL { control.appendingPathComponent("arguments") }
    /// The copy of the runner's `tmp` folder that the guest gets (`OutsideRunnerShares`).
    var guestTemporary: URL { volume.appendingPathComponent("guest-tmp", isDirectory: true) }
    /// Where a step's folders go to be deleted: out of the reach of the runner, which could put a link in the way. On
    /// the same disk as `work`, since they are moved there.
    var discarded: URL { volume.appendingPathComponent("discarded", isDirectory: true) }
    /// What `OutsideRunnerReaper` tells this runner's processes by: they may read the first and not the second.
    var insideMarker: URL { root.appendingPathComponent("inside-marker") }
    var outsideMarker: URL { root.appendingPathComponent("outside-marker") }

    /// A link to `root` whose path has no space in it. Atlassian's runner splits its own command lines at spaces, and
    /// kinhin's support folder is below "Application Support". Being short, it also fits a socket address.
    let link: URL

    var linkedWork: URL { link.appendingPathComponent("disk/work", isDirectory: true) }
    var linkedTemporary: URL { link.appendingPathComponent("disk/tmp", isDirectory: true) }

    init(directory: URL) throws {
        guard let root = Self.resolved(directory) else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .ENOENT)
        }
        guard !root.path.unicodeScalars.contains(where: { $0.value < 32 || $0 == ":" }) else {
            // Tart ends a shared folder's path at a colon.
            throw TartError.outsideRunnerUnavailable(
                vm: root.lastPathComponent, reason: "its folder's path has a character Tart cannot share")
        }
        self.root = root
        let digest = SHA256.hash(data: Data(root.path.utf8)).map { String(format: "%02x", $0) }.joined()
        link = Self.linkDirectory.appendingPathComponent("kinhin-or-\(digest.prefix(16))")
    }

    /// The user's own temporary folder (0700), whatever `TMPDIR` says: two processes must arrive at the same link.
    private static var linkDirectory: URL {
        #if canImport(Darwin)
            var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
            if confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count) > 0 {
                let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                return resolved(URL(fileURLWithPath: path)) ?? URL(fileURLWithPath: path)
            }
        #endif
        return FileManager.default.temporaryDirectory
    }

    /// `realpath`; Foundation's own resolving strips `/private`.
    static func resolved(_ url: URL) -> URL? {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(url.path, &buffer) != nil else { return nil }
        return URL(
            fileURLWithPath: String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self))
    }

    /// Creates or renews the link. macOS clears files of that folder it has not seen used for days, so the helper
    /// repeats this; the rename means there is no moment without it.
    func renewLink() throws {
        let fresh = link.path + ".\(getpid())"
        unlink(fresh)
        guard symlink(root.path, fresh) == 0, rename(fresh, link.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    func removeLink() { unlink(link.path) }
}
