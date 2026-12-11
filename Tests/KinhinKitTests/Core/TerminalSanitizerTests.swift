import XCTest

@testable import KinhinKit

final class TerminalSanitizerTests: XCTestCase {
    private func clean(_ chunks: [String]) -> String {
        var sanitizer = TerminalSanitizer()
        return chunks.map { sanitizer.append($0) }.joined() + sanitizer.finish()
    }

    func testStripsEscapeSequencesAndControlsButKeepsText() {
        let cases = [
            "a\u{1B}]52;c;ZXZpbA==\u{07}b": "ab",
            "a\u{1B}]0;title\u{1B}\\b": "ab",
            "a\u{1B}[2J\u{1B}[10;5H\u{1B}[?1049hb": "ab",
            "a\u{1B}Pq#0\u{1B}\\b\u{1B}_x\u{1B}\\c": "abc",
            "a\u{1B}c\u{1B}(0b": "ab",
            "a\u{9B}2Jb\u{9D}52;c;eA==\u{9C}c\u{85}": "abc",
            "a\u{07}\u{08}\u{0B}\u{0C}\u{0E}\u{7F}\u{00}b": "ab",
            "one\ttwo\r\nthree é 🎉\n": "one\ttwo\r\nthree é 🎉\n",
            "a\u{1B}[>4;2mb": "ab",
        ]
        for (input, expected) in cases {
            XCTAssertEqual(clean([input]), expected, input.debugDescription)
            XCTAssertEqual(clean(input.unicodeScalars.map { String($0) }), expected, "split " + input.debugDescription)
        }
    }

    func testKeepsColourAndResetsItAtTheEnd() {
        XCTAssertEqual(clean(["\u{1B}[1;3", "1mred\u{1B}", "[0m"]), "\u{1B}[1;31mred\u{1B}[0m")
        XCTAssertEqual(clean(["\u{1B}[8mhidden"]), "\u{1B}[8mhidden\u{1B}[0m")
        XCTAssertEqual(clean(["\u{9B}32mok\u{9B}m"]), "\u{1B}[32mok\u{1B}[m")
    }

    func testAnUnterminatedStringDoesNotSwallowTheRestOfTheLog() {
        XCTAssertEqual(clean(["a\u{1B}]52;c;never ends", "\nnext\n"]), "a\nnext\n")
    }
}
