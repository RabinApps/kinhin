import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `Tests/Fixtures/decisions` holds decisions of this engine that `cargo test -p kinhin-plan --test decisions` and
/// `cargo test -p kinhin-fleet --test engine decisions` make again in Rust. These tests fail when Swift would decide
/// anything else than what is recorded there. After a change that is meant to do that, record again with
/// `KINHIN_UPDATE_DECISIONS=1 swift test --filter DecisionCorpusTests`, and change the Rust engine to match.
final class DecisionCorpusTests: XCTestCase {
    private static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Fixtures/decisions")

    private var directory = FileManager.default.temporaryDirectory

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("decisions-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func assertRecorded(_ text: String, in name: String) throws {
        let file = Self.fixtures.appendingPathComponent(name)
        if ProcessInfo.processInfo.environment["KINHIN_UPDATE_DECISIONS"] == "1" {
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        let recorded = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
        let decided = text.split(separator: "\n")
        XCTAssertEqual(recorded.count, decided.count, name)
        let changed = zip(recorded, decided).enumerated().filter { $0.element.0 != $0.element.1 }
        XCTAssertTrue(
            changed.isEmpty,
            "\(changed.count) lines of \(name) are decided otherwise, line \((changed.first?.offset ?? 0) + 1) first. "
                + "If that is meant, record them again with KINHIN_UPDATE_DECISIONS=1.")
    }

    func testSwiftStillDecidesWhatIsRecorded() throws {
        try assertRecorded(DecisionCorpus.plans(count: 500, in: directory), in: "plans.jsonl")
    }

    func testTheEngineStillDoesWhatIsRecorded() async throws {
        for scenario in DecisionScenario.all {
            XCTAssertNoThrow(
                try ConfigLoader.parse(scenario.yaml, host: scenario.os == .macOS ? .macOS() : .linux), scenario.name)
        }
        try await assertRecorded(
            DecisionCorpus.passes(of: DecisionScenario.all, each: 8, in: directory), in: "engine.jsonl")
    }

    /// Many more of them than the repository keeps, for a comparison by hand: `KINHIN_DECISION_CASES` says how many, and
    /// `KINHIN_TRACE_DIR` where they go.
    func testRecordsManyDecisionsWhenAsked() async throws {
        let environment = ProcessInfo.processInfo.environment
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let count = environment["KINHIN_DECISION_CASES"].flatMap(Int.init),
            let target = environment[DecisionRecorder.environmentKey]
        else { throw XCTSkip("KINHIN_DECISION_CASES and KINHIN_TRACE_DIR are not set") }
        let folder = URL(fileURLWithPath: target)
        _ = try DecisionCorpus.plans(count: count, in: folder)
        let passes = try await DecisionCorpus.passes(of: DecisionScenario.all, each: count / 100, in: directory)
        try passes.write(to: folder.appendingPathComponent("engine-passes.txt"), atomically: true, encoding: .utf8)
    }
}
