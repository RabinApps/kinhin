import XCTest

@testable import KinhinKit

/// Parses the kernel/hypervisor escape probes with the shell that runs them, with no guest, so `scripts/check.sh`
/// catches a broken script before the live suites reach a real VM or container.
final class KernelEscapeAttacksScriptTests: XCTestCase {
    /// The VM probe is sent through `/bin/sh` (`TartHostileLiveTests.run`); the container probe through `bash`
    /// (`execRegistration`, which the Docker suite relies on for `/dev/tcp`).
    func testEveryProbeParses() throws {
        for (shell, script) in [
            ("/bin/sh", KernelEscapeAttacks.hypervisorScript),
            ("/bin/bash", KernelEscapeAttacks.containerScript),
            // The container probe is POSIX too, so it must also parse under /bin/sh.
            ("/bin/sh", KernelEscapeAttacks.containerScript),
        ] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: shell)
            process.arguments = ["-n", "-c", script]
            let errors = Pipe()
            process.standardError = errors
            try process.run()
            process.waitUntilExit()
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            XCTAssertEqual(process.terminationStatus, 0, "\(shell) -n: \(message)\n\(script)")
        }
    }
}
