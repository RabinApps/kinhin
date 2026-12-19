import XCTest

@testable import KinhinKit

final class MaturityTableTests: XCTestCase {
    /// The supported forges ran real jobs (docs/forges.md, What has been tested); Bitbucket is
    /// experimental until there is more interest.
    func testTheSupportedForgesAreLiveTestedAndBitbucketIsExperimental() {
        let supported: [ForgeID] = [.github, .gitea, .forgejo, .gitlab, .azuredevops, .buildkite]
        XCTAssertEqual(Set(ForgeID.allCases.filter { MaturityTable.maturity(of: $0) == .liveTested }), Set(supported))
        for forge in ForgeID.allCases where !supported.contains(forge) {
            XCTAssertEqual(MaturityTable.maturity(of: forge), .experimental, forge.rawValue)
        }
    }

    func testExperimentalForgesAreNotAlsoLiveTested() {
        XCTAssertEqual(MaturityTable.experimentalForges, [.bitbucket])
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
