import Foundation
import XCTest

@testable import kinhin_macos_helper

final class RpcTests: XCTestCase {
    private func answer(_ question: String) -> String {
        String(decoding: Rpc.answer(to: Data(question.utf8)), as: UTF8.self)
    }

    private func refusal(_ question: String) throws -> (id: Int, code: String) {
        let answer = try JSONSerialization.jsonObject(with: Rpc.answer(to: Data(question.utf8))) as? [String: Any]
        XCTAssertEqual(answer?["protocol"] as? Int, 1)
        XCTAssertNil(answer?["result"])
        let error = try XCTUnwrap(answer?["error"] as? [String: String])
        return (try XCTUnwrap(answer?["id"] as? Int), try XCTUnwrap(error["code"]))
    }

    func testWhatItDoesNotDoIsRefusedByName() throws {
        for (question, id, code) in [
            ("", 0, "invalidRequest"),
            (#"{"protocol":1}"#, 0, "invalidRequest"),
            (#"{"protocol":2,"id":4,"method":"ping"}"#, 4, "otherProtocol"),
            // Not made: see "Who may ask for a token" in 09-macos-helper.md.
            (#"{"protocol":1,"id":5,"method":"credential.get","params":{}}"#, 5, "unknownMethod"),
            (#"{"protocol":1,"id":6,"method":"sandbox.check"}"#, 6, "invalidParameters"),
            (#"{"protocol":1,"id":7,"method":"sandbox.check","params":{"readable":"/"}}"#, 7, "invalidParameters"),
            (
                #"{"protocol":1,"id":8,"method":"sandbox.check","params":{"readable":"/no","unreadable":"/no","end":true}}"#,
                8, "noSuchFile"
            ),
        ] {
            let refused = try refusal(question)
            XCTAssertEqual(refused.id, id, question)
            XCTAssertEqual(refused.code, code, question)
        }
    }

    func testALookAtARunWithoutProcessesFindsNone() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: file)
        defer { XCTAssertNoThrow(try FileManager.default.removeItem(at: file)) }
        for end in [false, true] {
            // The same file twice: no process may read it and may not.
            let marks = #"{"readable":"\#(file.path)","unreadable":"\#(file.path)","end":\#(end)}"#
            XCTAssertEqual(
                answer(#"{"protocol":1,"id":1,"method":"sandbox.check","params":\#(marks)}"#),
                #"{"id":1,"protocol":1,"result":{"isComplete":true,"processes":[]}}"# + "\n")
        }
    }
}
