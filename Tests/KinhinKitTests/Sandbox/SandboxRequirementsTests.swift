import XCTest

@testable import KinhinKit

final class SandboxRequirementsTests: XCTestCase {
    private func problem(_ requirements: SandboxRequirements) async -> String {
        do {
            _ = try await requirements.resolve()
            return ""
        } catch {
            return error.localizedDescription
        }
    }

    func testResolvesWhenEverythingFits() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let tools = try await fixture.requirements().resolve()
        XCTAssertEqual(tools, .init(node: "/opt/node/bin/node", ripgrep: "/opt/rg/bin/rg", srt: fixture.srt))
    }

    func testEachMissingToolIsNamedWithTheInstallCommand() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        for (tool, name) in [("node", "node"), ("rg", "ripgrep"), ("srt", "srt"), ("sandbox-exec", "sandbox-exec")] {
            let message = await problem(fixture.requirements(missing: [tool]))
            XCTAssertTrue(message.contains("\(name):"), message)
            // The error speaks of the machine it is shown on.
            XCTAssertTrue(message.contains(SandboxRequirements.installCommand), message)
        }
    }

    func testOldNodeIsRefused() async throws {
        let fixture = try SandboxFixture(node: "v22.11.0\n")
        defer { fixture.remove() }
        let message = await problem(fixture.requirements())
        XCTAssertTrue(message.contains("older than 22.12"), message)
    }

    func testAnUnpinnedSrtVersionIsRefused() async throws {
        let fixture = try SandboxFixture(srtVersion: "0.0.90")
        defer { fixture.remove() }
        let message = await problem(fixture.requirements())
        XCTAssertTrue(message.contains("0.0.90"), message)
    }

    func testAnUnknownSrtVersionIsRefused() async throws {
        let fixture = try SandboxFixture(srtVersion: nil)
        defer { fixture.remove() }
        let message = await problem(fixture.requirements())
        XCTAssertTrue(message.contains("cannot tell the version"), message)
    }
}
