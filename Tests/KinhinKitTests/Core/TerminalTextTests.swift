import XCTest

@testable import KinhinKit

/// `TerminalText.sanitize`: forge, runner and model text made safe for a terminal and for an agent.
final class TerminalTextTests: XCTestCase {
    private func clean(_ text: String) -> String { TerminalText.sanitize(text) }

    func testStripsEscapeSequencesIncludingColours() {
        XCTAssertEqual(clean("a\u{1B}[31mred\u{1B}[0mb"), "aredb")
        XCTAssertEqual(clean("a\u{1B}]0;pwned title\u{07}b"), "ab")
        XCTAssertEqual(clean("a\u{1B}]8;;https://evil.example\u{1B}\\link\u{1B}]8;;\u{1B}\\b"), "alinkb")
        XCTAssertEqual(clean("a\u{1B}]52;c;ZXZpbA==\u{07}b"), "ab")
        XCTAssertEqual(clean("a\u{1B}[2J\u{1B}[H\u{1B}[?1049hb"), "ab")
    }

    func testStripsEightBitC1Controls() {
        XCTAssertEqual(clean("a\u{9B}31mred\u{9B}0mb"), "aredb")
        XCTAssertEqual(clean("a\u{9D}0;title\u{9C}b"), "ab")
        XCTAssertEqual(clean("a\u{85}\u{80}\u{81}b"), "ab")
    }

    func testUnterminatedOSCDoesNotSwallowTheNextLine() {
        XCTAssertEqual(clean("a\u{1B}]0;never ends\nnext line"), "a\nnext line")
        XCTAssertEqual(clean("a\u{1B}]0;never ends"), "a")
    }

    func testStripsLoneControlsAndSeparators() {
        XCTAssertEqual(clean("a\u{00}b\u{07}c\u{08}d\u{7F}e\u{1B}"), "abcde")
        XCTAssertEqual(clean("ok\rfake"), "okfake", "a carriage return cannot overwrite the line")
        XCTAssertEqual(clean("a\u{2028}b\u{2029}c"), "a b c")
    }

    func testStripsBidiOverridesAndIsolates() {
        XCTAssertEqual(clean("a\u{202E}gpj.exe\u{202C}b"), "agpj.exeb")
        XCTAssertEqual(clean("a\u{2066}b\u{2067}c\u{2068}d\u{2069}"), "abcd")
        XCTAssertEqual(clean("a\u{1B}\u{202E}b"), "ab")
    }

    func testKeepsNewlinesTabsAndOrdinaryUnicode() {
        let text = "one\ttwo\nthree é 日本語 👨‍👩‍👧‍👦 🎉 🇯🇵 العربية"
        XCTAssertEqual(clean(text), text)
        XCTAssertEqual(clean(""), "")
    }
}
