import XCTest

@testable import KinhinKit

final class HostPressureWindowTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    /// A sample at `percent` CPU and RAM, with the RAM figure read as a share of 100 GB.
    private func usage(cpu: Double?, memory: Double) -> HostUsage {
        HostUsage(cpuPercent: cpu, memoryUsedGB: memory, memoryTotalGB: 100)
    }

    func testPressureNeedsTheWholeWindow() {
        var window = HostPressureWindow(threshold: 90, window: 300)
        XCTAssertEqual(window.record(usage(cpu: 95, memory: 10), now: start), [])
        XCTAssertEqual(window.record(usage(cpu: 95, memory: 10), now: start.addingTimeInterval(299)), [])
        XCTAssertEqual(window.record(usage(cpu: 95, memory: 10), now: start.addingTimeInterval(300)), [.cpu])
    }

    func testADipResetsTheWindow() {
        var window = HostPressureWindow(threshold: 90, window: 300)
        _ = window.record(usage(cpu: 95, memory: 10), now: start)
        _ = window.record(usage(cpu: 40, memory: 10), now: start.addingTimeInterval(200))
        // Back over the threshold: the window starts again from here, not from the first high sample.
        XCTAssertEqual(window.record(usage(cpu: 95, memory: 10), now: start.addingTimeInterval(250)), [])
        XCTAssertEqual(window.record(usage(cpu: 95, memory: 10), now: start.addingTimeInterval(549)), [])
        XCTAssertEqual(window.record(usage(cpu: 95, memory: 10), now: start.addingTimeInterval(550)), [.cpu])
    }

    func testCPUAndMemoryAreTrackedSeparately() {
        var window = HostPressureWindow(threshold: 90, window: 60)
        _ = window.record(usage(cpu: 10, memory: 95), now: start)
        XCTAssertEqual(window.record(usage(cpu: 10, memory: 95), now: start.addingTimeInterval(60)), [.memory])
    }

    func testTheFirstCPUSampleHasNoReadingButMemoryStillCounts() {
        var window = HostPressureWindow(threshold: 90, window: 60)
        _ = window.record(usage(cpu: nil, memory: 95), now: start)
        XCTAssertEqual(window.record(usage(cpu: nil, memory: 95), now: start.addingTimeInterval(60)), [.memory])
        XCTAssertNil(window.overSince[.cpu])
    }

    func testAMissingSampleChangesNothing() {
        var window = HostPressureWindow(threshold: 90, window: 60)
        _ = window.record(usage(cpu: 95, memory: 10), now: start)
        XCTAssertEqual(window.record(nil, now: start.addingTimeInterval(30)), [])
        XCTAssertEqual(window.record(usage(cpu: 95, memory: 10), now: start.addingTimeInterval(60)), [.cpu])
    }

    func testSustainedNamesWhatIsUnderPressureAtTheLastSample() {
        var window = HostPressureWindow(threshold: 90, window: 60)
        _ = window.record(usage(cpu: 95, memory: 10), now: start)
        XCTAssertEqual(window.sustained, [])
        _ = window.record(usage(cpu: 95, memory: 10), now: start.addingTimeInterval(60))
        XCTAssertEqual(window.sustained, [.cpu])
        _ = window.record(usage(cpu: 10, memory: 10), now: start.addingTimeInterval(61))
        XCTAssertEqual(window.sustained, [])
    }
}
