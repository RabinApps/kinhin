import Foundation

@testable import KinhinKit

/// The Swift half of `Tests/CTestSandbox/sandbox.c`, run from its load-time constructor in every test process.
///
/// The constructor has already pointed `KINHIN_SUPPORT_DIR` and `TART_HOME` at a private folder. This confirms the
/// support folder really resolved there (and pins it, since kinhin reads it once), removes the folder at exit, and
/// stops the process the moment a test would start a real `tart`, `container` or `docker`: a unit test that needs one
/// uses a fake (`FakeTart`, `FakeShell`, a script in a temp folder), never the user's own.
enum TestSandbox {
    /// The tools that can start, stop or delete a VM or container.
    static let forbiddenTools: Set<String> = ["tart", "container", "docker"]

    nonisolated(unsafe) private static var root = ""

    static func install(root: String, supportDir: String) {
        self.root = root
        // Forces the support folder to resolve now, so a later change to the environment cannot redirect it.
        let resolved = Paths.appSupport.resolvingSymlinksInPath().path
        guard resolved == URL(fileURLWithPath: supportDir).resolvingSymlinksInPath().path else {
            die("the support folder resolved to \(resolved), not the sandbox \(supportDir)")
        }
        atexit { _ = try? FileManager.default.removeItem(atPath: TestSandbox.root) }
        ProcessLaunchGuard.install { process in
            guard let violation = violation(executable: process.executableURL?.path, arguments: process.arguments ?? [])
            else { return }
            die("a test started a real \(violation) (\((process.arguments ?? []).joined(separator: " ")))")
        }
    }

    /// The tool's name when `executable` (or the command `/usr/bin/env` is asked to find) is a real runtime binary, that
    /// is one outside the temp folders a test makes its fake scripts in.
    static func violation(executable: String?, arguments: [String]) -> String? {
        guard let executable else { return nil }
        var path = executable
        var name = (path as NSString).lastPathComponent
        if name == "env", let first = arguments.first(where: { !$0.hasPrefix("-") && !$0.contains("=") }) {
            path = first
            name = (first as NSString).lastPathComponent
        }
        guard forbiddenTools.contains(name) else { return nil }
        let temporary = [NSTemporaryDirectory(), "/tmp/", "/private/tmp/", "/var/folders/", "/private/var/folders/"]
        return temporary.contains(where: { path.hasPrefix($0) }) ? nil : name
    }

    private static func die(_ why: String) -> Never {
        let message = """
            kinhin test sandbox: \(why).
            Unit tests must not touch the real support folder or a real tart, container or docker (issue #240); give the \
            code under test a fake runner or a temp folder.

            """
        FileHandle.standardError.write(Data(message.utf8))
        fatalError(message)
    }
}

/// Called by the constructor in `Tests/CTestSandbox/sandbox.c`.
@_cdecl("kinhin_test_sandbox_install")
public func kinhinTestSandboxInstall(_ root: UnsafePointer<CChar>, _ supportDir: UnsafePointer<CChar>) {
    TestSandbox.install(root: String(cString: root), supportDir: String(cString: supportDir))
}
