import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class TaskMultiLineConfigTests: XCTestCase {
    func testAMultiLineCommandIsReadBackAsWritten() throws {
        var draft = TaskDraft()
        draft.name = "multi"
        draft.run = "cd /tmp\n\trm -f x # \"quoted\" \\n\r\necho done\u{2028}end\u{1B}"
        draft.env = ["A": "one\ntwo"]
        let task = try draft.definition()
        let yaml = try TasksConfigEditor.inserting(task, into: "labels: [self-hosted]\n")
        let parsed = try ConfigLoader.parse(yaml, host: .macOS()).tasks
        XCTAssertEqual(parsed.map(\.run), [task.run])
        XCTAssertEqual(parsed.map(\.env), [task.env])
    }
}
