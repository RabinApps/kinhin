import Foundation
import XCTest

@testable import kinhin_macos_helper

/// The program itself: `rpc`, `detach` and what it says to anything else.
final class HelperMainTests: XCTestCase {
    func testItAnswersOneQuestion() throws {
        let question = #"{"protocol":1,"id":1,"method":"ping","params":{}}"# + "\n"
        let output = try HelperProgram.run(HelperProgram.path(), ["rpc"], input: question)
        XCTAssertEqual(output.code, 0, output.errors)
        XCTAssertEqual(output.text, #"{"id":1,"protocol":1,"result":{"version":"1.0"}}"# + "\n")
    }

    func testAnythingElseGetsTheUsage() throws {
        for arguments in [[], ["rpc", "more"], ["credential.get"]] {
            let pipe = Pipe()
            let code = HelperMain.run(arguments, input: .nullDevice, output: pipe.fileHandleForWriting)
            XCTAssertEqual(code, 64, "\(arguments)")
        }
        let pipe = Pipe()
        XCTAssertEqual(HelperMain.run(["rpc"], input: .nullDevice, output: pipe.fileHandleForWriting), 0)
        try pipe.fileHandleForWriting.close()
        let answer = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertTrue(answer.contains("invalidRequest"), answer)
    }

    /// Only `managername` is asked, which changes nothing.
    func testNothingThatADetachedProgramStartsReachesLaunchd() throws {
        let ask = "/bin/launchctl managername"
        let control = try HelperProgram.run("/bin/sh", ["-c", ask])
        try XCTSkipUnless(control.code == 0, "this run cannot reach launchd to begin with: \(control.errors)")
        let output = try HelperProgram.run(
            HelperProgram.path(), ["detach", "/bin/bash", "-c", "/bin/sh -c '\(ask)' || echo refused"])
        XCTAssertEqual(output.code, 0, output.errors)
        XCTAssertEqual(output.text, "refused\n", output.errors)
    }

    /// As a run does it: the first shell reads up to the `exec`, the detached one reads the rest.
    func testADetachedShellReadsTheRestOfTheScript() throws {
        let script = "echo first\nexec '\(try HelperProgram.path())' detach /bin/bash -s\necho second\n"
        let output = try HelperProgram.run("/bin/bash", ["--noprofile", "--norc", "-s"], input: script)
        XCTAssertEqual(output.text, "first\nsecond\n", output.errors)
    }

    func testWhatCannotBeStartedEndsWith98() throws {
        for (arguments, reason) in [
            ([], "full path"), (["bash"], "full path"),
            (["/no/such/program"], "cannot run /no/such/program: No such file"),
        ] {
            let output = try HelperProgram.run(HelperProgram.path(), ["detach"] + arguments)
            XCTAssertEqual(output.code, 98)
            XCTAssertTrue(output.errors.contains(reason), output.errors)
        }
        XCTAssertEqual(HelperMain.run(["detach"], input: .nullDevice, output: .nullDevice), 98)
    }
}
