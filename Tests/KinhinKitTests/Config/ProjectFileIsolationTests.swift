import XCTest

@testable import KinhinKit

/// A hostile repository's `.kinhin/config.yml` cannot loosen the isolation its own jobs get.
final class ProjectFileIsolationTests: XCTestCase {
    func testARepositoryFileCannotChangeIsolation() {
        for key in [
            "isolation: none", "runner_user_sudo: true", "runner_sandbox: false", "tart_softnet: false",
            "share_cache: true", "runtime: host",
        ] {
            XCTAssertThrowsError(try ProjectFileLoader.parse(Data("\(key)\n".utf8)), key)
            XCTAssertThrowsError(try ProjectFileLoader.parse(Data("toolchains:\n  \(key)\n".utf8)), key)
        }
    }
}
