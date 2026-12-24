import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class SizingConfigEditorTests: XCTestCase {
    private var dir: URL!
    private var file: URL { dir.appendingPathComponent("config.yaml") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "sizing-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func write(_ sections: String) throws {
        let head = """
            accounts:
              - name: github
                forge: github
                scope: "acme/widgets"
            labels: ["self-hosted", "macos"]

            """
        try (head + sections).write(to: file, atomically: true, encoding: .utf8)
    }

    private var text: String { get throws { try String(contentsOf: file, encoding: .utf8) } }

    func testEachRuntimeIsSizedInPlace() throws {
        try write("vm:\n  cpu: 4 # cores\ncontainer:\n  image: ci # keep\ndocker:\n  image: ci\n")

        try SizingConfigEditor.apply(.init(cpus: 6, memoryGB: 12), runtime: .tart, to: file, host: .macOS())
        try SizingConfigEditor.apply(.init(cpus: 3), runtime: .appleContainer, to: file, host: .macOS())
        try SizingConfigEditor.apply(.init(memoryGB: 6), runtime: .docker, to: file, host: .macOS())

        let config = try ConfigLoader.load(from: file, host: .macOS())
        XCTAssertEqual([config.vm.cpuCount, config.vm.memoryGB], [6, 12])
        XCTAssertEqual(config.container?.cpus, 3)
        XCTAssertEqual(config.docker?.memoryGB, 6)
        XCTAssertTrue(try text.contains("cpu: 6  # cores"))
        XCTAssertTrue(try text.contains("image: ci # keep"))
    }

    func testSectionsIndentedDeeperThanTwoSpacesAreEditedInPlace() throws {
        try write("vm:\n    cpu: 4\ncontainer:\n    image: ci\n    cpus: 2\n")

        try SizingConfigEditor.apply(.init(cpus: 6, memoryGB: 12), runtime: .tart, to: file, host: .macOS())
        try SizingConfigEditor.apply(.init(cpus: 3), runtime: .appleContainer, to: file, host: .macOS())

        let config = try ConfigLoader.load(from: file, host: .macOS())
        XCTAssertEqual([config.vm.cpuCount, config.vm.memoryGB, config.container?.cpus], [6, 12, 3])
    }

    func testAnInstanceStartedLargerTakesMoreThanOneSlot() {
        var record = VMRecord(id: "kinhin-1-a", phase: .busy)
        record.runtimeID = .docker
        record.cpus = 8
        record.memoryGB = 16
        var input = ScalePlan.Input(
            records: [record], demand: [:], attached: [], maxRunners: 10, capacityCap: 10,
            poolCaps: [.docker: 5], existingPools: [.docker], defaultRuntime: .docker)
        input.shapes = [.docker: .init(cpu: 2, memoryGB: 4)]

        XCTAssertEqual(ScalePlan.headroom(.docker, records: [record], input: input), 1)

        input.poolCaps = [:]
        XCTAssertEqual(ScalePlan.headroom(.docker, records: [record], input: input), 6)
    }

    func testMinRunnersTopUpStopsBesideALargerInstance() {
        var record = VMRecord(id: "kinhin-1-a", phase: .busy)
        record.runtimeID = .docker
        record.cpus = 8
        record.memoryGB = 16
        var input = ScalePlan.Input(
            records: [record], demand: [:], attached: [], maxRunners: 10, capacityCap: 5,
            poolCaps: [.docker: 5], existingPools: [.docker], defaultRuntime: .docker)
        input.minRunners = 3
        input.shapes = [.docker: .init(cpu: 2, memoryGB: 4)]

        XCTAssertEqual(ScalePlan.make(input).slots.count, 1)
    }

    func testNamedPoolIsSizedAlone() throws {
        try write("container:\n  image: ci\n  pools:\n    big: { labels: [big] }\n    small: { labels: [small] }\n")

        try SizingConfigEditor.apply(
            .init(cpus: 8, memoryGB: 16), runtime: .appleContainer, pool: "big", to: file, host: .macOS())

        let pools = try XCTUnwrap(ConfigLoader.load(from: file, host: .macOS()).container?.pools)
        XCTAssertEqual(pools.first { $0.name == "big" }?.memoryGB, 16)
        XCTAssertEqual(pools.first { $0.name == "small" }?.memoryGB, 8)
    }

    func testNamedPoolsRequireChoosingOne() throws {
        try write("container:\n  image: ci\n  pools:\n    big: { labels: [big] }\n")
        let before = try text

        XCTAssertThrowsError(
            try SizingConfigEditor.apply(.init(cpus: 3), runtime: .appleContainer, to: file, host: .macOS())
        ) {
            XCTAssertTrue($0.localizedDescription.contains("big"))
        }
        XCTAssertEqual(try text, before)
    }

    func testRejectedChangesWriteNothing() throws {
        try write("docker:\n  image: ci\n")
        let before = try text

        XCTAssertThrowsError(try SizingConfigEditor.apply(.init(), runtime: .docker, to: file, host: .macOS()))
        XCTAssertThrowsError(try SizingConfigEditor.apply(.init(cpus: 0), runtime: .docker, to: file, host: .macOS()))
        XCTAssertThrowsError(
            try SizingConfigEditor.apply(.init(cpus: 2), runtime: .appleContainer, to: file, host: .macOS()))
        XCTAssertThrowsError(
            try SizingConfigEditor.apply(.init(cpus: 2), runtime: .docker, pool: "x", to: file, host: .macOS()))
        XCTAssertThrowsError(try SizingConfigEditor.apply(.init(cpus: 2), runtime: .host, to: file, host: .macOS()))

        XCTAssertEqual(try text, before)
    }

    func testRecordKeepsTheSizeItStartedWith() throws {
        try write("vm:\n  cpu: 4\n  memory_gb: 8\n")
        var record = VMRecord(id: "kinhin-1-a", phase: .cloning)
        record.runtimeID = .tart
        record.stampShape(from: try ConfigLoader.load(from: file, host: .macOS()))

        XCTAssertEqual([record.cpus, record.memoryGB], [4, 8])
        XCTAssertFalse(ScalePlan.isResized(record, shape: .init(cpu: 4, memoryGB: 8)))
        XCTAssertTrue(ScalePlan.isResized(record, shape: .init(cpu: 6, memoryGB: 8)))
    }
}
