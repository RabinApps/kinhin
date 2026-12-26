import XCTest

@testable import KinhinKit

final class MaturityTableTests: XCTestCase {
    /// Every forge but Kinhin Relay ran real jobs (docs/forges.md, What has been tested).
    func testEveryForgeButRelayIsLiveTested() {
        for forge in ForgeID.allCases where forge != .kinhinRelay {
            XCTAssertEqual(MaturityTable.maturity(of: forge), .liveTested, forge.rawValue)
        }
    }

    func testExperimentalForgesAreNotAlsoLiveTested() {
        XCTAssertEqual(MaturityTable.experimentalForges, [.kinhinRelay])
        XCTAssertTrue(Set(MaturityTable.experimentalForges).isDisjoint(with: MaturityTable.liveTestedForges))
    }

    func testEveryRuntimeIsLiveTested() {
        for runtime in RuntimeID.allCases {
            XCTAssertEqual(MaturityTable.maturity(of: runtime), .liveTested, runtime.rawValue)
        }
        XCTAssertEqual(MaturityTable.tartLinux, .liveTested)
    }

    func testEveryRuntimeAndForgeHasAnAnswer() {
        for runtime in RuntimeID.allCases { _ = MaturityTable.maturity(of: runtime) }
        XCTAssertEqual(MaturityTable.liveTestedRuntimes.count, Set(MaturityTable.liveTestedRuntimes).count)
    }
}
