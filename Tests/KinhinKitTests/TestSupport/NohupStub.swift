import Foundation

/// A `nohup` for registration scripts run by a test. macOS `nohup` exits 127 ("can't detach from console") for a
/// process with no login session, such as the per-runner user CI's runner starts under with `sudo`, so the real one
/// makes a test's outcome depend on who runs it. This one keeps what the scripts need: SIGHUP ignored, then `exec`.
enum NohupStub {
    /// Writes the stub into `directory` and returns `path` with that directory first.
    static func path(installingInto directory: URL, before path: String) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stub = directory.appendingPathComponent("nohup")
        try "#!/bin/sh\ntrap '' HUP\nexec \"$@\"\n".write(to: stub, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stub.path)
        return "\(directory.path):\(path)"
    }
}
