import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `tart_cache:` bounds Tart's OCI pull cache: the config keys, the `tart prune` arguments and when a prune runs.
final class TartCachePruneTests: XCTestCase {
    private static let account = """
        accounts:
          - name: github
            forge: github
            scope: "acme/widgets"
        """

    private func parse(_ section: String) throws -> KinhinConfig {
        try ConfigLoader.parse("\(Self.account)\n\(section)\n", host: .macOS())
    }

    func testNoSectionMeansNoBound() throws {
        let cfg = try parse("")
        XCTAssertNil(cfg.tartCache)
    }

    func testBothBoundsParse() throws {
        let cfg = try parse("tart_cache:\n  max_gb: 50\n  max_age_days: 7\n")
        XCTAssertEqual(cfg.tartCache, KinhinConfig.TartCacheConfig(maxGB: 50, maxAgeDays: 7))
        XCTAssertEqual(cfg.tartCache?.isBounded, true)
    }

    func testZeroMeansNoLimitAndIsNotBounded() throws {
        let cfg = try parse("tart_cache:\n  max_gb: 0\n  max_age_days: 0\n")
        XCTAssertEqual(cfg.tartCache?.isBounded, false)
    }

    func testNegativeBoundsAreRejected() {
        XCTAssertThrowsError(try parse("tart_cache:\n  max_gb: -1\n"))
        XCTAssertThrowsError(try parse("tart_cache:\n  max_age_days: -3\n"))
    }

    func testPruneArgumentsCarryOnlyTheBoundsSet() {
        XCTAssertEqual(
            TartController.pruneCacheArguments(spaceBudgetGB: 50, olderThanDays: 7),
            ["prune", "--entries", "caches", "--space-budget", "50", "--older-than", "7"])
        XCTAssertEqual(
            TartController.pruneCacheArguments(spaceBudgetGB: 50, olderThanDays: nil),
            ["prune", "--entries", "caches", "--space-budget", "50"])
        XCTAssertEqual(
            TartController.pruneCacheArguments(spaceBudgetGB: nil, olderThanDays: 7),
            ["prune", "--entries", "caches", "--older-than", "7"])
    }

    func testAnUnboundedConfigRunsNothing() async throws {
        let cfg = try parse("")
        let detail = try await TartCachePrune.run(config: cfg)
        XCTAssertNil(detail)
    }

    // MARK: the pull guard

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var markerDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        markerDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "tart-prune-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        // A scratch directory that is already gone (or was never made) is nothing to clean up.
        try? FileManager.default.removeItem(at: markerDirectory)
        try super.tearDownWithError()
    }

    private var marker: URL { markerDirectory.appendingPathComponent("tart-last-pull") }

    private func guardFor(pullRunning: Bool, now clock: Date) -> TartPullGuard {
        TartPullGuard(pullInProgress: { pullRunning }, markerURL: marker, now: { clock })
    }

    private func writeMarker(_ text: String) throws {
        try FileManager.default.createDirectory(at: markerDirectory, withIntermediateDirectories: true)
        try text.write(to: marker, atomically: true, encoding: .utf8)
    }

    /// The prune's error when the guard holds it back, or nil when it ran.
    private func deferral(_ cfg: KinhinConfig, guard pullGuard: TartPullGuard, tart: FakeTart) async throws
        -> TartCachePrune.Deferred?
    {
        do {
            _ = try await TartCachePrune.run(config: cfg, pullGuard: pullGuard, tart: tart)
            return nil
        } catch let deferred as TartCachePrune.Deferred {
            return deferred
        }
    }

    func testARunningPullDefersThePrune() async throws {
        let tart = FakeTart()
        let cfg = try parse("tart_cache:\n  max_gb: 50\n")
        let deferred = try await deferral(cfg, guard: guardFor(pullRunning: true, now: now), tart: tart)
        XCTAssertEqual(deferred?.reason, "a tart pull or clone is in progress")
        XCTAssertTrue(tart.pruneCalls.isEmpty)
    }

    func testTheHealingFixReportsAHeldBackPruneAsDeferredNotDone() async throws {
        let tart = FakeTart()
        let cfg = try parse("tart_cache:\n  max_gb: 50\n")
        do {
            let detail = try await HealingHostActions.pruneTartCacheFix(
                config: cfg, pullGuard: guardFor(pullRunning: true, now: now), tart: tart)
            XCTFail("a held-back prune must not report success: \(detail)")
        } catch EngineError.healingDeferred(let reason) {
            XCTAssertEqual(reason, "a tart pull or clone is in progress")
        }
        XCTAssertTrue(tart.pruneCalls.isEmpty)

        let detail = try await HealingHostActions.pruneTartCacheFix(
            config: cfg, pullGuard: guardFor(pullRunning: false, now: now), tart: tart)
        XCTAssertEqual(detail, "pruned Tart's OCI cache (budget 50 GB)")
        XCTAssertEqual(tart.pruneCalls.count, 1)
    }

    func testAPullFinishedWithinAnHourDefersThePrune() async throws {
        try writeMarker(String(now.addingTimeInterval(-10 * 60).timeIntervalSince1970))
        let tart = FakeTart()
        let cfg = try parse("tart_cache:\n  max_gb: 50\n")
        let deferred = try await deferral(cfg, guard: guardFor(pullRunning: false, now: now), tart: tart)
        XCTAssertEqual(deferred?.reason, "a tart pull finished 10 min ago")
        XCTAssertTrue(tart.pruneCalls.isEmpty)
    }

    func testAPullFinishedLongAgoLetsThePruneRun() async throws {
        try writeMarker(String(now.addingTimeInterval(-2 * 60 * 60).timeIntervalSince1970))
        let tart = FakeTart()
        let cfg = try parse("tart_cache:\n  max_gb: 50\n  max_age_days: 7\n")
        let detail = try await TartCachePrune.run(
            config: cfg, pullGuard: guardFor(pullRunning: false, now: now), tart: tart)
        XCTAssertNotNil(detail)
        XCTAssertEqual(tart.pruneCalls.count, 1)
        XCTAssertEqual(tart.pruneCalls.first?.spaceBudgetGB, 50)
        XCTAssertEqual(tart.pruneCalls.first?.olderThanDays, 7)
    }

    func testAMissingOrUnreadableMarkerMeansNoRecentPull() async throws {
        let cfg = try parse("tart_cache:\n  max_gb: 50\n")

        let missing = FakeTart()
        let missingDetail = try await TartCachePrune.run(
            config: cfg, pullGuard: guardFor(pullRunning: false, now: now), tart: missing)
        XCTAssertNotNil(missingDetail)
        XCTAssertEqual(missing.pruneCalls.count, 1)

        try writeMarker("not a timestamp")
        let garbage = FakeTart()
        let garbageDetail = try await TartCachePrune.run(
            config: cfg, pullGuard: guardFor(pullRunning: false, now: now), tart: garbage)
        XCTAssertNotNil(garbageDetail)
        XCTAssertEqual(garbage.pruneCalls.count, 1)
    }

    func testAFutureMarkerFarAheadDoesNotBlockForever() async throws {
        try writeMarker(String(now.addingTimeInterval(10 * 60 * 60).timeIntervalSince1970))
        let tart = FakeTart()
        let cfg = try parse("tart_cache:\n  max_gb: 50\n")
        _ = try await TartCachePrune.run(
            config: cfg, pullGuard: guardFor(pullRunning: false, now: now), tart: tart)
        XCTAssertEqual(tart.pruneCalls.count, 1)
    }

    func testRecordedPullBlocksUntilTheGraceWindowPasses() async throws {
        TartPullGuard.recordPullFinished(at: now, marker: marker)
        let during = await guardFor(pullRunning: false, now: now.addingTimeInterval(59 * 60)).blockingReason()
        let after = await guardFor(pullRunning: false, now: now.addingTimeInterval(61 * 60)).blockingReason()
        XCTAssertNotNil(during)
        XCTAssertNil(after)
    }

    func testPgrepExitCodesDecideWhetherAPullRuns() async {
        let matched = PgrepShell(exitCode: 0)
        let none = PgrepShell(exitCode: 1)
        let broken = PgrepShell(exitCode: 2)
        let matchedRunning = await TartPullGuard.pullProcessRunning(shell: matched)
        let noneRunning = await TartPullGuard.pullProcessRunning(shell: none)
        let brokenRunning = await TartPullGuard.pullProcessRunning(shell: broken)
        XCTAssertTrue(matchedRunning)
        XCTAssertFalse(noneRunning)
        XCTAssertTrue(brokenRunning, "a check that cannot run must not be read as no pull")
        XCTAssertEqual(matched.calls, [["/usr/bin/pgrep", "-f", "tart (pull|clone)"]])
    }

    /// `tart clone` of a registry ref pulls into the same cache, so the live check must see it as well as `tart pull`.
    func testThePgrepPatternMatchesPullsAndClonesOnly() throws {
        let pattern = try NSRegularExpression(pattern: TartPullGuard.pullOrClonePattern)
        func matches(_ line: String) -> Bool {
            pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
        }
        XCTAssertTrue(matches("/opt/homebrew/bin/tart pull ghcr.io/cirruslabs/macos-sequoia-xcode:latest"))
        XCTAssertTrue(matches("/opt/homebrew/bin/tart clone ghcr.io/cirruslabs/macos-sequoia-xcode:latest kinhin-1-a"))
        XCTAssertFalse(matches("/opt/homebrew/bin/tart run kinhin-1-a"))
        XCTAssertFalse(matches("/opt/homebrew/bin/tart prune --entries caches"))
    }
}

/// Answers every command with one exit code and records the argv.
private final class PgrepShell: ShellRunning, @unchecked Sendable {
    private let exitCode: Int32
    private(set) var calls: [[String]] = []

    init(exitCode: Int32) { self.exitCode = exitCode }

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        calls.append(argv)
        return ShellResult(exitCode: exitCode, stdout: "", stderr: "")
    }
}
