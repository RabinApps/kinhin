import Foundation
import XCTest

@testable import KinhinKit

final class InstallSourceTests: XCTestCase {
    private func classify(_ path: String, cask: [String: String] = [:], files: Set<String> = []) -> InstallSource {
        InstallSource.classify(executable: path, caskApps: cask, fileExists: { files.contains($0) })
    }

    func testTheAppIsTheCasksOnlyWhenTheCaskroomLinksToThisApp() {
        let path = "/Applications/kinhin.app/Contents/Resources/bin/kinhin"
        XCTAssertEqual(
            classify(path, cask: ["/Applications/kinhin.app": "/opt/homebrew"]),
            .cask(app: "/Applications/kinhin.app", brewPrefix: "/opt/homebrew"))
        XCTAssertEqual(
            classify(path, cask: ["/Users/a/Applications/kinhin.app": "/opt/homebrew"]),
            .app(app: "/Applications/kinhin.app"))
    }

    func testFormulaNpmAndManagedInstalls() {
        XCTAssertEqual(
            classify("/opt/homebrew/Cellar/kinhin-cli/0.1.0/bin/kinhin"), .formula(brewPrefix: "/opt/homebrew"))
        XCTAssertEqual(
            classify("/usr/lib/node_modules/@kinhin/cli/node_modules/@kinhin/cli-linux-x64/kinhin"),
            .npm(prefix: "/usr", package: "@kinhin/cli"))
        XCTAssertEqual(
            classify("/home/a/.nvm/versions/node/v22.0.0/lib/node_modules/kinhin-cli-linux-arm64/kinhin"),
            .npm(prefix: "/home/a/.nvm/versions/node/v22.0.0", package: "kinhin-cli"))
        XCTAssertEqual(
            classify("/home/a/.local/share/kinhin/versions/0.1.0/kinhin"),
            .managed(dataDirectory: "/home/a/.local/share/kinhin"))
    }

    func testEverythingElseIsUnmanaged() {
        for path in [
            "/src/kinhin/.build/release/kinhin",
            "/src/kinhin/.build/kinhin.app/Contents/Resources/bin/kinhin",
            "/Users/a/project/node_modules/@kinhin/cli-darwin-arm64/kinhin",
            "/Users/a/.npm/_npx/abc/node_modules/@kinhin/cli-darwin-arm64/kinhin",
            "/Users/a/Library/pnpm/global/5/.pnpm/x/lib/node_modules/@kinhin/cli-darwin-arm64/kinhin",
            "/usr/local/bin/kinhin",
        ] {
            XCTAssertEqual(classify(path), .unmanaged, path)
        }
        // A project that happens to be called lib is not npm's global folder.
        XCTAssertEqual(
            classify(
                "/src/lib/node_modules/@kinhin/cli-darwin-arm64/kinhin", files: ["/src/lib/package.json"]), .unmanaged)
    }

    func testTheNpxCacheIsRecognized() {
        XCTAssertTrue(InstallSource.isNpxCache("/Users/a/.npm/_npx/0f1/node_modules/@kinhin/cli-darwin-arm64/kinhin"))
        XCTAssertFalse(InstallSource.isNpxCache("/usr/lib/node_modules/@kinhin/cli-linux-x64/kinhin"))
    }

    func testCaskroomLinksAndTheBinLinkAreReadFromDisk() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("install-source-\(UUID().uuidString)").resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("Applications/kinhin.app")
        let cli = app.appendingPathComponent("Contents/Resources/bin/kinhin")
        let caskroom = root.appendingPathComponent("brew/Caskroom/kinhin/0.1.0")
        let bin = root.appendingPathComponent("bin")
        for folder in [cli.deletingLastPathComponent(), caskroom, bin] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data().write(to: cli)
        try FileManager.default.createSymbolicLink(
            at: caskroom.appendingPathComponent("kinhin.app"), withDestinationURL: app)
        try FileManager.default.createSymbolicLink(at: bin.appendingPathComponent("kinhin"), withDestinationURL: cli)

        let brew = root.appendingPathComponent("brew").path
        XCTAssertEqual(
            InstallSource.detect(executable: cli.path, brewPrefixes: [brew]),
            .cask(app: app.path, brewPrefix: brew))
        XCTAssertEqual(
            InstallSource.binDirectory(executable: cli.path, invoked: "kinhin", searchPath: bin.path, home: root.path),
            bin.path)
    }
}
