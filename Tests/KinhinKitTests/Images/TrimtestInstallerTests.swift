import XCTest

@testable import KinhinKit

/// The shell step a bake runs to install trimtest: the asset it downloads, the verification it performs and where it
/// ends up. The script is generated on the host, so its content is what the guest will run.
final class TrimtestInstallerTests: XCTestCase {
    private let hex = String(repeating: "a", count: 64)

    func testAPinnedReleaseDownloadsItsTagAndVerifiesTheChecksum() {
        let script = TrimtestInstaller.script(
            for: .init(version: "v1.2.3", checksum: "sha256:\(hex)"))
        XCTAssertTrue(script.contains("https://github.com/trimtest/trimtest/releases/download/v1.2.3/${asset}"))
        XCTAssertTrue(script.contains("asset=\"trimtest-${platform}-${arch}\""))
        XCTAssertTrue(script.contains("Darwin) platform=\"darwin\""))
        XCTAssertTrue(script.contains("Linux) platform=\"linux\""))
        XCTAssertTrue(script.contains("printf '%s  %s\\n' '\(hex)'"))
        XCTAssertTrue(script.contains("sha256sum -c -"))
        XCTAssertTrue(script.contains("shasum -a 256 -c"))
        XCTAssertTrue(script.contains("install -m 0755 \"$tmp/$asset\" \"/usr/local/bin/trimtest\""))
        XCTAssertTrue(script.contains("\"/usr/local/bin/trimtest\" --version"))
        XCTAssertFalse(script.contains("not checksum-verified"))
    }

    func testLatestUsesTheLatestReleasePathAndSaysItIsUnverified() {
        let script = TrimtestInstaller.script(for: .init(version: "latest"))
        XCTAssertTrue(script.contains("https://github.com/trimtest/trimtest/releases/latest/download/${asset}"))
        XCTAssertTrue(script.contains("not checksum-verified"))
        XCTAssertFalse(script.contains("sha256sum -c"))
    }

    func testAMirrorKeepsTheReleaseLayout() {
        let script = TrimtestInstaller.script(
            for: .init(
                version: "v1.2.3", checksum: "sha256:\(hex)", baseURL: "https://mirror.example.com/releases"))
        XCTAssertTrue(script.contains("https://mirror.example.com/releases/download/v1.2.3/${asset}"))
    }

    /// A failing download or a mismatched checksum stops the bake: the script runs under `set -euo pipefail` and the
    /// installer is invoked as a failing step.
    func testTheScriptFailsFast() {
        let script = TrimtestInstaller.script(for: .init(version: "v1.2.3", checksum: "sha256:\(hex)"))
        XCTAssertTrue(script.hasPrefix("set -euo pipefail"))
        XCTAssertTrue(script.contains("curl -fsSL"))
    }

    func testUnsupportedGuestsAreNamed() {
        let script = TrimtestInstaller.script(for: .init(version: "v1.2.3", checksum: "sha256:\(hex)"))
        XCTAssertTrue(script.contains("unsupported guest OS"))
        XCTAssertTrue(script.contains("unsupported architecture"))
    }
}
