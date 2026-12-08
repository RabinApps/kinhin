import XCTest

@testable import KinhinKit

final class RelayPoolMapTests: XCTestCase {
    private let facts = RelayFleetFacts(
        pools: [
            .docker: RelayPoolFacts(slots: 1, cpus: 2, memoryMB: 4096),
            .tart: RelayPoolFacts(slots: 2, cpus: 4, memoryMB: 8192),
            .appleContainer: RelayPoolFacts(slots: 0, cpus: 2, memoryMB: 2048),
        ],
        runnerVersion: "2.330.0")

    func testTheMostWantedPoolsComeFirstBecauseOnlyTwoAreRouted() {
        func order(_ runtimes: [RuntimeID]) -> [String] {
            let facts = RelayFleetFacts(
                pools: Dictionary(
                    uniqueKeysWithValues: runtimes.map { ($0, RelayPoolFacts(slots: 1, cpus: 1, memoryMB: 1024)) }),
                runnerVersion: "x")
            return RelayPoolMap.pools(facts).map(\.id)
        }
        XCTAssertEqual(order([.host, .docker, .appleContainer, .tart]), ["tart", "appleContainer", "docker", "host"])
        XCTAssertEqual(order([.host, .tart]), ["tart", "host"], "the macOS VM first, the host as the second place")
        XCTAssertEqual(order([.host, .docker]), ["docker", "host"], "a VM pool goes ahead of the host")
    }

    func testMacOSPoolsComeFirstAsTheMachinesOwnPlace() {
        let pools = RelayPoolMap.pools(facts)
        XCTAssertEqual(pools.map(\.id), ["tart", "appleContainer", "docker"])
        XCTAssertEqual(pools.map(\.os), [.macos, .linux, .linux])
        XCTAssertEqual(pools[1].slots, 1, "a pool whose caps are spent still offers one slot")
        XCTAssertEqual(pools[0].vm, RelayPool.VM(cpus: 4, memoryGb: 8))
        XCTAssertEqual(pools[0].labels, ["self-hosted", "macos", RelayPoolMap.hostArch.rawValue, "kinhin-tart"])
    }

    func testAPoolIdNamesItsRuntime() {
        XCTAssertEqual(RelayPoolMap.runtime(forPool: "tart", in: facts), .tart)
        XCTAssertEqual(RelayPoolMap.runtime(forPool: "appleContainer", in: facts), .appleContainer)
        XCTAssertNil(RelayPoolMap.runtime(forPool: "host", in: facts), "not one of this fleet's pools")
        XCTAssertNil(RelayPoolMap.runtime(forPool: "windows", in: facts))
    }

    func testConnectNeedsAPool() throws {
        let connect = try XCTUnwrap(RelayPoolMap.connect(machineID: "m", facts: facts, kinhinVersion: "1", device: nil))
        XCTAssertEqual(connect.pools.count, 3)
        XCTAssertEqual(connect.protocolVersion, 2)
        XCTAssertNil(
            RelayPoolMap.connect(
                machineID: "m", facts: RelayFleetFacts(pools: [:], runnerVersion: "x"), kinhinVersion: "1"))
    }
}
