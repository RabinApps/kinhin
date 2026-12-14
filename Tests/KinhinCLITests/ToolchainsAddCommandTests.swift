import XCTest

@testable import KinhinKit
@testable import kinhin

final class ToolchainsAddCommandTests: XCTestCase {
    func testParsesIDsAndThePool() throws {
        let parsed = try ToolchainsCommand.parseAdd(["elixir", "--pool", "big", "erlang@27"])
        XCTAssertEqual(parsed.ids, ["elixir", "erlang@27"])
        XCTAssertEqual(parsed.pool, "big")
    }

    func testNeedsAnIDAndAPoolValue() {
        for args in [[], ["--pool", "big"], ["jq", "--pool"], ["jq", "--force"]] {
            XCTAssertThrowsError(try ToolchainsCommand.parseAdd(args), "\(args)")
        }
    }
}
