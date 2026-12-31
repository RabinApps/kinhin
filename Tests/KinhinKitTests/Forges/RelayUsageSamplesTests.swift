import XCTest

@testable import KinhinKit

final class RelayUsageSamplesTests: XCTestCase {
    func testNoSamplesMeansNoUsage() {
        XCTAssertNil(RelayUsageSamples(cpus: 4, memoryMB: 8192).usage)
    }

    func testContainerPercentsAreSharesOfTheInstancesCores() throws {
        var samples = RelayUsageSamples(cpus: 4, memoryMB: 8192)
        for percent in [100.0, 200, 400] {
            samples.add(ResourceUsage(cpuPercent: percent, memoryUsedMB: Int(percent) * 10), perInstanceCores: false)
        }
        let usage = try XCTUnwrap(samples.usage)
        XCTAssertEqual(usage.cpuPeak, 1.0)
        XCTAssertEqual(usage.cpuP95, 1.0)
        XCTAssertEqual(usage.memoryPeakMb, 4000)
        XCTAssertEqual(usage.samples, 3)
        XCTAssertEqual(usage.cpus, 4)
        XCTAssertEqual(usage.memoryMb, 8192)
    }

    func testTartPercentsAreAlreadyShares() throws {
        var samples = RelayUsageSamples(cpus: 4, memoryMB: 8192)
        samples.add(ResourceUsage(cpuPercent: 50), perInstanceCores: true)
        XCTAssertEqual(try XCTUnwrap(samples.usage).cpuPeak, 0.5)
    }

    func testP95IgnoresAShortSpike() {
        let values = Array(repeating: 0.2, count: 99) + [1.0]
        XCTAssertEqual(RelayUsageSamples.p95(values), 0.2)
        XCTAssertNil(RelayUsageSamples.p95([]))
    }
}
