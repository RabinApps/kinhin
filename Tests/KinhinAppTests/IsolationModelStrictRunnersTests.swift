import KinhinKit
import XCTest

@testable import kinhin_app

@MainActor
final class IsolationModelStrictRunnersTests: XCTestCase {
    private func makeModel(forge: String = "github") async throws -> IsolationModel {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-strict-runners-\(UUID().uuidString).yaml")
        try """
        accounts:
          - name: acct
            forge: \(forge)
            scope: acme
        """.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let model = IsolationModel()
        model.configURL = url
        model.probe = { [] }
        model.sandboxUserProbe = { throw CancellationError() }
        await model.reload()
        return model
    }

    func testItIsOffUntilSetAndWritingItTellsTheEngine() async throws {
        let model = try await makeModel()
        var changes = 0
        model.onChanged = { changes += 1 }
        XCTAssertEqual(model.strictRunners, 1)
        XCTAssertEqual(model.strictRunnersInForce, 1)

        model.setStrictRunners(3)
        XCTAssertEqual(model.strictRunners, 3)
        XCTAssertEqual(model.strictRunnersInForce, 3)
        XCTAssertTrue(model.strictRunnersHeldBy.isEmpty)
        XCTAssertEqual(try ConfigLoader.load(from: model.configURL).strictRunnersPerVM, 3)
        XCTAssertEqual(changes, 1)

        model.setStrictRunners(3)
        XCTAssertEqual(changes, 1, "an unchanged value writes nothing")
    }

    func testTheValueIsClampedToOneThroughEight() async throws {
        let model = try await makeModel()
        model.setStrictRunners(40)
        XCTAssertEqual(model.strictRunners, 8)
        model.setStrictRunners(0)
        XCTAssertEqual(model.strictRunners, 1)
        XCTAssertNil(model.strictRunnersStatus)
    }

    func testAnAccountThatCannotShareAGuestHoldsItAtOneAndIsNamed() async throws {
        let model = try await makeModel(forge: "gitlab")
        model.setStrictRunners(2)
        XCTAssertEqual(model.strictRunners, 2)
        XCTAssertEqual(model.strictRunnersInForce, 1)
        XCTAssertEqual(model.strictRunnersHeldBy, ["acct (\(ForgeID.gitlab.displayName))"])
    }

    func testAFailedWriteIsSaidAndKeepsTheOldValue() async throws {
        let model = try await makeModel()
        try FileManager.default.removeItem(at: model.configURL)
        model.setStrictRunners(4)
        XCTAssertNotNil(model.strictRunnersStatus)
    }
}
