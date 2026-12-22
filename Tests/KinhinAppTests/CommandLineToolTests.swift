import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// The command line link, entirely in scratch folders.
@MainActor
final class CommandLineToolTests: XCTestCase {
    private var root: URL!
    private var cli: URL!
    private var tool: CommandLineTool!
    private let files = FileManager.default

    override func setUp() async throws {
        try await super.setUp()
        root = files.temporaryDirectory.appendingPathComponent("cli-tool-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        cli = try makeBinary("Apps/kinhin.app/Contents/Resources/bin/kinhin")
        tool = CommandLineTool(cli: cli, home: root.path)
        // The scratch stand-ins for /opt/homebrew/bin, /usr/local/bin and ~/.local/bin.
        tool.directories = ["brew", "usr", "local"].map { root.appendingPathComponent($0).path }
        tool.localBin = tool.directories[2]
        tool.isReadOnly = { _ in false }
    }

    override func tearDown() async throws {
        try? files.removeItem(at: root)
        try await super.tearDown()
    }

    @discardableResult
    private func makeBinary(_ path: String) throws -> URL {
        let url = root.appendingPathComponent(path)
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: url)
        return url
    }

    private func link(_ directory: Int, to destination: String) throws {
        try files.createDirectory(atPath: tool.directories[directory], withIntermediateDirectories: true)
        try files.createSymbolicLink(atPath: tool.directories[directory] + "/kinhin", withDestinationPath: destination)
    }

    private func destination(_ directory: Int) throws -> String {
        try files.destinationOfSymbolicLink(atPath: tool.directories[directory] + "/kinhin")
    }

    func testInstallsIntoTheFirstWritableFolder() throws {
        try files.createDirectory(atPath: tool.directories[1], withIntermediateDirectories: true)
        XCTAssertEqual(tool.state(), .notInstalled(directory: tool.directories[1]))

        try tool.install()

        XCTAssertEqual(try destination(1), cli.path)
        XCTAssertEqual(tool.state(), .installed(link: tool.directories[1] + "/kinhin", inLocalBin: false))
    }

    func testCreatesTheLocalBinFolderWhenNoOtherExists() throws {
        try tool.install()
        XCTAssertEqual(tool.state(), .installed(link: tool.directories[2] + "/kinhin", inLocalBin: true))
    }

    func testNeverOverwritesAnotherKinhin() throws {
        let other = try makeBinary("brew/kinhin")
        XCTAssertEqual(tool.state(), .foreign(path: other.path, source: nil))
        XCTAssertThrowsError(try tool.install())
        XCTAssertEqual(try Data(contentsOf: other), Data("#!/bin/sh\n".utf8))
    }

    func testNamesWhoOwnsAForeignLinkAndLeavesIt() throws {
        let formula = try makeBinary("Cellar/kinhin-cli/1.0.0/bin/kinhin")
        try link(0, to: formula.path)
        XCTAssertEqual(tool.state(), .foreign(path: tool.directories[0] + "/kinhin", source: "brew formula"))
        XCTAssertThrowsError(try tool.install())
        XCTAssertEqual(try destination(0), formula.path)
    }

    func testRepointsALinkIntoAnotherCopyOfTheApp() throws {
        let gone = root.appendingPathComponent("Old/kinhin.app/Contents/Resources/bin/kinhin").path
        try link(0, to: gone)
        XCTAssertEqual(tool.state(), .otherCopy(link: tool.directories[0] + "/kinhin"))

        try tool.install()

        XCTAssertEqual(try destination(0), cli.path)
    }

    func testNothingIsOfferedUnbundledOrFromAReadOnlyVolume() {
        XCTAssertEqual(CommandLineTool(cli: nil, home: root.path).state(), .notBundled)
        tool.isReadOnly = { _ in true }
        XCTAssertEqual(tool.state(), .needsMove)
        XCTAssertThrowsError(try tool.install())
    }

    func testTheSettingsModelOffersAndReportsTheInstall() throws {
        let suite = "cli-tool-\(UUID().uuidString)"
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let model = AppSectionModel(prefs: prefs, updates: UpdateController())
        model.commandLineTool = tool
        XCTAssertEqual(model.commandLineButtonTitle, "Install command line tool")

        model.installCommandLineTool()

        XCTAssertEqual(model.commandLineTitle, "Installed")
        XCTAssertNil(model.commandLineButtonTitle)
        XCTAssertTrue(model.commandLineShowsPathHint)
        XCTAssertNil(model.commandLineError)
    }

    func testTheDaemonIsInstalledByTheBundledCLI() {
        let search: () -> String? = { "/elsewhere/kinhin" }
        XCTAssertEqual(BundledCLI.daemonInstaller(bundled: cli, isBundledApp: true, search: search), cli.path)
        XCTAssertNil(BundledCLI.daemonInstaller(bundled: nil, isBundledApp: true, search: search))
        XCTAssertEqual(
            BundledCLI.daemonInstaller(bundled: nil, isBundledApp: false, search: search), "/elsewhere/kinhin")
    }
}
