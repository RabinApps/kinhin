import XCTest

@testable import KinhinKit

/// Admission between processes; a second `InstanceLedger` on the same directory stands in for another one.
final class InstanceLedgerTests: XCTestCase {
    private let directory = TaskTestDates.temporaryDirectory()

    private func ledger() -> InstanceLedger { InstanceLedger(directory: directory) }

    private func admit(
        _ ledger: InstanceLedger, _ name: String, macOS: Bool = true, total: Int = 4, at second: TimeInterval = 0
    ) throws -> InstanceLedger.Blockage? {
        let entry = InstanceLedger.Entry(
            name: "kinhintask-\(name)", runtime: .tart, isMacOS: macOS,
            since: Date(timeIntervalSince1970: 1_000 + second))
        return try ledger.admit(
            entry, limits: .init(total: total, isMacOS: macOS), listed: [], ticket: entry.name)
    }

    func testWaitersAreServedFirstComeFirstServed() throws {
        let (a, b, early, late) = (ledger(), ledger(), ledger(), ledger())
        XCTAssertNil(try admit(a, "a"))
        XCTAssertNil(try admit(b, "b"))
        XCTAssertEqual(try admit(early, "early", at: 1), .macOS(running: 2))
        XCTAssertNotNil(try admit(late, "late", at: 2))
        a.release("kinhintask-a")
        XCTAssertNotNil(try admit(late, "late", at: 2), "the earlier waiter's turn")
        XCTAssertNil(try admit(early, "early", at: 1))
        b.release("kinhintask-b")
        XCTAssertNil(try admit(late, "late", at: 2))
    }

    func testALinuxInstancePassesAMacOSWaiterTheMacOSLimitHoldsBack() throws {
        let (a, b, waiter, linux) = (ledger(), ledger(), ledger(), ledger())
        XCTAssertNil(try admit(a, "a"))
        XCTAssertNil(try admit(b, "b"))
        XCTAssertNotNil(try admit(waiter, "waiter", at: 1))
        XCTAssertNil(try admit(linux, "linux", macOS: false, at: 2))
    }

    func testALaterCallerLeavesRoomWithinAnEarlierWaitersLimit() throws {
        let (a, b, small, big) = (ledger(), ledger(), ledger(), ledger())
        XCTAssertNil(try admit(a, "a", macOS: false))
        XCTAssertNil(try admit(b, "b", macOS: false))
        XCTAssertEqual(try admit(small, "small", macOS: false, total: 2, at: 1), .total(running: 2, limit: 2))
        // A bigger instance shape's limit must not let later callers keep the Mac too full for the earlier one.
        XCTAssertNotNil(try admit(big, "big", macOS: false, total: 8, at: 2))
        a.release("kinhintask-a")
        XCTAssertNotNil(try admit(big, "big", macOS: false, total: 8, at: 2))
        XCTAssertNil(try admit(small, "small", macOS: false, total: 2, at: 1))
    }

    func testAWaiterThatEndedOrGaveUpHoldsNothingBack() throws {
        var (a, b) = (ledger(), ledger())
        XCTAssertNil(try admit(a, "a"))
        XCTAssertNil(try admit(b, "b"))
        var gone: InstanceLedger? = ledger()
        XCTAssertNotNil(try admit(try XCTUnwrap(gone), "gone", at: 1))
        let quitter = ledger()
        XCTAssertNotNil(try admit(quitter, "quitter", at: 2))
        gone = nil  // closes its files, as the end of its process would
        quitter.withdraw("kinhintask-quitter")
        (a, b) = (ledger(), ledger())  // and the holders
        XCTAssertNil(try admit(a, "c", at: 3))
    }

    func testConcurrentCallersNeverExceedTheLimit() async throws {
        let running = Locked((now: 0, most: 0))
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<12 {
                let slots = TaskInstanceSlots(ledger: ledger())
                group.addTask {
                    let name = "kinhintask-\(index)"
                    try await slots.acquire(
                        name, runtime: .tart, limits: .init(total: 4, isMacOS: true), timeout: 30,
                        pollInterval: .milliseconds(2), running: { [] })
                    running.withLock {
                        $0.now += 1
                        $0.most = max($0.most, $0.now)
                    }
                    try await Task.sleep(for: .milliseconds(5))
                    running.withLock { $0.now -= 1 }
                    slots.release(name)
                }
            }
            try await group.waitForAll()
        }
        XCTAssertEqual(running.withLock { $0.most }, TaskSlotLimits.macOSVMLimit)
        XCTAssertEqual(try ledger().live(), [])
    }
}
