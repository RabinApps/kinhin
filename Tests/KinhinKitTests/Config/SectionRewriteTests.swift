import XCTest

@testable import KinhinKit

/// Rewriting a `container:` / `docker:` section must neither drop keys nor duplicate the section.
final class SectionRewriteTests: XCTestCase {
    private static let head = """
        accounts:
          - name: github
            forge: github
            scope: "acme/widgets"
        labels: ["self-hosted", "macos"]

        """

    func testDockerRewriteKeepsProvisionScript() throws {
        let yaml = Self.head + "docker:\n  image: docker-ci\n  provision_script: \"/tmp/setup.sh\"\n"
        let snapshot = try XCTUnwrap(GeneralConfigEditor.snapshot(from: yaml).docker)
        XCTAssertEqual(snapshot.provisionScript, "/tmp/setup.sh")
        XCTAssertTrue(GeneralConfigEditor.sectionText(snapshot).contains("provision_script: \"/tmp/setup.sh\""))
    }

    func testToggleReplacesASectionWhoseHeaderHasAComment() throws {
        let yaml = Self.head + "docker:   # the Linux pool\n  image: old\n"
        let updated = try GeneralConfigEditor.replaceSectionToggle("docker", present: true, in: yaml) {
            "docker:\n  image: new"
        }
        XCTAssertEqual(updated, Self.head + "docker:   # the Linux pool\n  image: new")
    }

    func testToggleRemovesASectionWhoseHeaderHasAComment() throws {
        let yaml = Self.head + "container: # apple\n  image: old\n"
        let updated = try GeneralConfigEditor.replaceSectionToggle("container", present: false, in: yaml) { nil }
        XCTAssertFalse(updated.contains("container"))
    }

    func testFieldEditUnderACommentedHeaderDoesNotDuplicateTheSection() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "section-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("config.yaml")
        try (Self.head + "docker: # linux\n  image: docker-ci\n  max_slots: 4\n")
            .write(to: file, atomically: true, encoding: .utf8)

        _ = try GeneralConfigEditor.apply(.dockerMaxSlots(2), to: file)

        let updated = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(updated.components(separatedBy: "docker:").count - 1, 1)
        XCTAssertEqual(try ConfigLoader.load(from: file).docker?.maxSlots, 2)
    }
}
