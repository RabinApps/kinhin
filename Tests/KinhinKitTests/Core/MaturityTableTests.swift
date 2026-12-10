import XCTest

@testable import KinhinKit

final class MaturityTableTests: XCTestCase {
    /// The launch forges ran real jobs in the end-to-end suite (docs/e2e-testing.md); Buildkite, Azure DevOps and
    /// Bitbucket are experimental until there is more interest.
    func testTheLaunchForgesAreLiveTestedAndTheRestAreExperimental() {
        let launch: [ForgeID] = [.github, .gitea, .forgejo, .gitlab]
        XCTAssertEqual(Set(ForgeID.allCases.filter { MaturityTable.maturity(of: $0) == .liveTested }), Set(launch))
        for forge in ForgeID.allCases where !launch.contains(forge) {
            XCTAssertEqual(MaturityTable.maturity(of: forge), .experimental, forge.rawValue)
        }
    }

    func testExperimentalForgesAreNotAlsoLiveTested() {
        XCTAssertEqual(MaturityTable.experimentalForges, [.azuredevops, .buildkite, .bitbucket, .kinhinRelay])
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
