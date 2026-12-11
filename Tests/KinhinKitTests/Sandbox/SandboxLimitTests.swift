import XCTest

@testable import KinhinKit

final class SandboxLimitTests: XCTestCase {
    func testSimulatorCommandsAreRecognised() {
        for command in [
            "xcrun simctl boot x", "xcodebuild -destination 'platform=iOS Simulator,name=x' test",
            "xcodebuild -sdk iphonesimulator build",
        ] {
            XCTAssertEqual(SandboxLimit.required(by: command), .simulator, command)
        }
    }

    func testSigningCommandsAreRecognised() {
        for command in [
            "codesign --sign 'Developer ID Application' a.app", "codesign -f -s ABC123 a",
            "security unlock-keychain -p x build.keychain", "xcodebuild -exportArchive -archivePath a",
            "xcodebuild CODE_SIGN_IDENTITY='Apple Development' build", "xcrun notarytool submit a.zip",
        ] {
            XCTAssertEqual(SandboxLimit.required(by: command), .codeSigning, command)
        }
    }

    func testOrdinaryBuildsAreAllowed() {
        for command in [
            "swift build", "xcodebuild -scheme a -destination platform=macOS build",
            "xcodebuild CODE_SIGN_IDENTITY= build", "codesign -s - a.out", "codesign --verify a.app",
            "echo simulated",
        ] {
            XCTAssertNil(SandboxLimit.required(by: command), command)
        }
    }

    func testBlockedSimulatorIsNamedFromTheOutput() throws {
        let line = try XCTUnwrap(
            SandboxLimit.explanation(forOutput: "error: not connected to CoreSimulatorService"))
        XCTAssertTrue(line.contains("iOS Simulator"), line)
        XCTAssertNil(SandboxLimit.explanation(forOutput: "all good"))
    }
}
