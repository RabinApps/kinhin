import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `image_updates:` and the per-image `update:`: parsing, defaults, the bounds the loader enforces, and the editors
/// that rewrite the `images:` section keeping it.
final class ImageUpdatesConfigTests: XCTestCase {
    private static let head = """
        accounts:
          - name: github
            forge: github
            scope: "acme"
        labels: [self-hosted, arm64]
        """

    private func invalidMessage(_ yaml: String, file: StaticString = #filePath, line: UInt = #line) -> String {
        do {
            _ = try ConfigLoader.parse(yaml, host: .macOS())
            XCTFail("expected a ConfigError", file: file, line: line)
            return ""
        } catch ConfigError.invalid(let why) {
            return why
        } catch {
            XCTFail("expected ConfigError.invalid, got \(error)", file: file, line: line)
            return ""
        }
    }

    func testDefaultsToNotifyOnceADay() throws {
        let cfg = try ConfigLoader.parse(Self.head, host: .macOS())
        XCTAssertEqual(
            cfg.imageUpdates, KinhinConfig.ImageUpdatesConfig(mode: .notify, checkIntervalHours: 24, quietMinutes: 10))
    }

    func testParsesEveryKey() throws {
        let cfg = try ConfigLoader.parse(
            """
            \(Self.head)
            image_updates:
              mode: auto
              check_interval_hours: 6
              quiet_minutes: 30
            """, host: .macOS())
        XCTAssertEqual(cfg.imageUpdates.mode, .auto)
        XCTAssertEqual(cfg.imageUpdates.checkIntervalHours, 6)
        XCTAssertEqual(cfg.imageUpdates.quietMinutes, 30)
    }

    func testAnImageUpdateOverridesTheGlobalModeAndOtherImagesInheritIt() throws {
        let cfg = try ConfigLoader.parse(
            """
            \(Self.head)
            image_updates:
              mode: approve
            images:
              - name: xcode
                labels: [xcode]
                update: auto
              - name: plain
                labels: [plain]
            """, host: .macOS())
        let updates = cfg.imageUpdates
        XCTAssertEqual(updates.effectiveMode(override: cfg.images[0].update), .auto)
        XCTAssertEqual(updates.effectiveMode(override: cfg.images[1].update), .approve)
        XCTAssertNil(cfg.images[1].update)
    }

    func testRejectsAnUnknownMode() {
        let why = invalidMessage("\(Self.head)\nimage_updates:\n  mode: always\n")
        XCTAssertTrue(why.contains("image_updates.mode must be one of off, notify, approve, auto"), why)
        let image = invalidMessage(
            "\(Self.head)\nimages:\n  - name: xcode\n    labels: [xcode]\n    update: sometimes\n")
        XCTAssertTrue(image.contains("images[0].update must be one of"), image)
    }

    func testRejectsOutOfRangeNumbers() {
        for hours in [0, 169] {
            let why = invalidMessage("\(Self.head)\nimage_updates:\n  check_interval_hours: \(hours)\n")
            XCTAssertTrue(why.contains("image_updates.check_interval_hours must be between 1 and 168"), why)
        }
        for minutes in [0, 1441] {
            let why = invalidMessage("\(Self.head)\nimage_updates:\n  quiet_minutes: \(minutes)\n")
            XCTAssertTrue(why.contains("image_updates.quiet_minutes must be between 1 and 1440"), why)
        }
    }

    func testRejectsAnUnknownKeyUnderImageUpdates() {
        XCTAssertThrowsError(try ConfigLoader.parse("\(Self.head)\nimage_updates:\n  modee: auto\n", host: .macOS()))
    }

    /// The app rewrites the whole `images:` section from its list, so a key the editor drops would be lost on save.
    func testTheImagesEditorKeepsTheUpdateMode() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("iu-\(UUID().uuidString).yaml")
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        try "\(Self.head)\n".write(to: file, atomically: true, encoding: .utf8)

        try ImagesConfigEditor.apply(
            [KinhinConfig.ImageConfig(name: "xcode", labels: ["xcode"], update: .approve)], to: file, host: .macOS())

        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains("update: approve"), text)
        XCTAssertEqual(try ImagesConfigEditor.parsed(from: text).first?.update, .approve)
        XCTAssertEqual(try ConfigLoader.parse(text, host: .macOS()).images.first?.update, .approve)
    }
}
