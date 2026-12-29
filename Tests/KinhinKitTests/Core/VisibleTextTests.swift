import XCTest

@testable import KinhinKit

/// Nothing in a text shown for review may hide or move what is around it.
final class VisibleTextTests: XCTestCase {
    func testInvisibleAndReorderingCharactersAreSpelledOut() {
        let cases = [
            "a\u{1B}[2Kb": "a<U+001B>[2Kb", "a\rb": "a<U+000D>b", "a\u{8}b": "a<U+0008>b", "a\u{9B}b": "a<U+009B>b",
            "a\u{202E}b": "a<U+202E>b", "a\u{2066}b": "a<U+2066>b", "a\u{200B}b": "a<U+200B>b",
            "a\u{2028}b": "a<U+2028>b", "a\u{A0}b": "a<U+00A0>b", "a\u{E0041}b": "a<U+E0041>b",
            "a\u{3164}b": "a<U+3164>b", "a\0b": "a<U+0000>b", "a\u{7F}b": "a<U+007F>b",
        ]
        for (text, shown) in cases {
            XCTAssertEqual(VisibleText.render(text), shown)
            XCTAssertEqual(TerminalText.sanitize(shown), shown, "it must survive the printer")
        }
        XCTAssertEqual(VisibleText.render("café 日本語 🎉\tx\n"), "café 日本語 🎉\tx\n")
    }

    func testLinesAreNumberedAndACarriageReturnShows() {
        XCTAssertEqual(VisibleText.numberedLines("a\r\nb\n"), ["1 | a<U+000D>", "2 | b"])
        XCTAssertEqual(VisibleText.numberedLines("a\n\nb"), ["1 | a", "2 | ", "3 | b"])
        let ten = VisibleText.numberedLines(String(repeating: "x\n", count: 10))
        XCTAssertEqual([ten.first, ten.last], [" 1 | x", "10 | x"])
    }
}
