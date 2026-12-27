/// Text from someone else, shown so that nothing in it can hide. `TerminalText` removes what could drive a terminal;
/// here it is spelled out (`<U+001B>`), because the reader has to judge the text itself: a script that will run as an
/// administrator, in which an escape sequence could blank out a line and a direction mark could reorder one.
public enum VisibleText {
    /// `text` with every invisible or reordering character written as its code. Line breaks and tabs stay.
    public static func render(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if scalar == "\n" || scalar == "\t" || !isHidden(scalar) {
                result.append(scalar)
            } else {
                result.append(contentsOf: code(scalar).unicodeScalars)
            }
        }
        return String(result)
    }

    /// The lines of `text`, numbered as an editor would. Split on line feeds alone, so a carriage return shows.
    public static func numberedLines(_ text: String) -> [String] {
        var lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.count > 1, lines.last?.isEmpty == true { lines.removeLast() }
        let width = String(lines.count).count
        return lines.enumerated().map { index, line in
            let number = String(index + 1)
            return String(repeating: " ", count: width - number.count) + number + " | " + render(line)
        }
    }

    /// Whether `text` has none of the characters `render` would spell out, nor a line break or tab.
    static func isPlain(_ text: String) -> Bool { !text.unicodeScalars.contains(where: isHidden) }

    private static func code(_ scalar: Unicode.Scalar) -> String {
        let hex = String(scalar.value, radix: 16, uppercase: true)
        return "<U+" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex + ">"
    }

    private static func isHidden(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned, .surrogate: return true
        case .spaceSeparator: return scalar != " "
        default:
            // Fillers and variation selectors, which draw nothing, and the blank Braille cell.
            return scalar.properties.isDefaultIgnorableCodePoint || scalar.value == 0x2800
        }
    }
}
