import KinhinKit
import XCTest

@testable import kinhin_app

@MainActor
final class IsolationModelAccountsTests: XCTestCase {
    private func makeModel(_ yaml: String) async throws -> IsolationModel {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-isolation-model-\(UUID().uuidString).yaml")
        try yaml.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let model = IsolationModel()
        model.configURL = url
        model.probe = { [] }
        model.sandboxUserProbe = { throw CancellationError() }
        await model.reload()
        return model
    }

    func testChoosingAnAccountsLevelWritesItAndTellsTheEngine() async throws {
        let model = try await makeModel(
            """
            base_image: ghcr.io/cirruslabs/ubuntu:latest
            accounts:
              - name: team
                forge: bitbucket
                scope: acme
            """)
        var changes = 0
        model.onChanged = { changes += 1 }
        XCTAssertEqual(model.accounts.map(\.refused), [true])

        model.setIsolation(.shared, account: "team")
        XCTAssertEqual(model.accounts.map(\.isolation), [.shared])
        XCTAssertEqual(model.accounts.map(\.refused), [false])
        XCTAssertEqual(try ConfigLoader.load(from: model.configURL).accounts.first?.isolation, .shared)
        XCTAssertEqual(changes, 1)
        XCTAssertNil(model.saveStatus)

        model.setIsolation(.strict, account: "gone")
        XCTAssertNotNil(model.saveStatus)
        XCTAssertEqual(changes, 1)
    }
}
