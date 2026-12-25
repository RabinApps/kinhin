import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The age of the Linux kernel Apple containers boot, and whether `container` recommends another one.
final class AppleContainerKernelTests: XCTestCase {
    private var dir: URL!
    private let kernelName = "vmlinux-6.18.56-208-debug"

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-kernel-age-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    /// Lays the directory out as `container` does: the kernel file and a link naming the default.
    private func installKernel() throws {
        let file = dir.appendingPathComponent(kernelName)
        try Data().write(to: file)
        // The file's own date must not be taken for the install date.
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: file.path)
        try FileManager.default.createSymbolicLink(
            at: dir.appendingPathComponent("default.kernel-arm64"), withDestinationURL: file)
    }

    private func probe(_ properties: ShellResult, daysLater: Double = 0) async -> AppleContainerKernel? {
        let shell = FakeShell()
        shell.scriptedResponses = [.init(whenContainsAll: ["property", "list"], properties)]
        return await AppleContainerKernel.probe(
            shell: shell, binary: "/usr/local/bin/container", directory: dir,
            now: Date().addingTimeInterval(daysLater * 86_400 + 60))
    }

    private func properties(recommending kernel: String) -> ShellResult {
        ShellResult(
            exitCode: 0, stdout: #"{"kernel":{"binaryPath":"opt/kata/share/kata-containers/\#(kernel)"}}"#, stderr: "")
    }

    func testTheRecommendedKernelIsReportedWithItsAgeAndHowToUpdateIt() async throws {
        try installKernel()
        let kernel = await probe(properties(recommending: kernelName), daysLater: 40)
        XCTAssertEqual(kernel, AppleContainerKernel(name: kernelName, ageDays: 40, recommended: kernelName))
        XCTAssertNil(kernel?.warning)
        let line = try XCTUnwrap(kernel?.summaryLine)
        XCTAssertTrue(line.contains("installed 40 days ago ✓"), line)
        XCTAssertTrue(line.contains("container system kernel set --recommended --force"), line)
    }

    func testAnotherRecommendedKernelIsAWarningWithTheCommand() async throws {
        try installKernel()
        let kernel = await probe(properties(recommending: "vmlinux-6.19.2-210"), daysLater: 1)
        let warning = try XCTUnwrap(kernel?.warning)
        XCTAssertTrue(warning.contains("\(kernelName), installed 1 day ago"), warning)
        XCTAssertTrue(warning.contains("recommends vmlinux-6.19.2-210"), warning)
        XCTAssertTrue(warning.contains(AppleContainerKernel.updateCommand), warning)
    }

    func testAnUnknownRecommendationIsNotAWarning() async throws {
        try installKernel()
        for answer in [
            ShellResult(exitCode: 64, stdout: "", stderr: "unknown option"),
            ShellResult(exitCode: 0, stdout: "[kernel]", stderr: ""),
            ShellResult(exitCode: 0, stdout: #"{"kernel":{}}"#, stderr: ""),
        ] {
            let kernel = await probe(answer)
            XCTAssertEqual(kernel, AppleContainerKernel(name: kernelName, ageDays: 0, recommended: nil))
            XCTAssertNil(kernel?.warning)
            XCTAssertTrue(kernel?.summaryLine.contains("installed today — to update") == true)
        }
    }

    func testNoDefaultKernelIsNotReported() async {
        let kernel = await probe(properties(recommending: kernelName))
        XCTAssertNil(kernel)
    }
}
