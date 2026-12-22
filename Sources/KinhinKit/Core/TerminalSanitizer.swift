/// Makes text from an untrusted program safe to write to a terminal: escape sequences (clipboard writes, cursor
/// movement, titles), C0 and C1 control characters (8-bit CSI and OSC included), DEL, line and paragraph separators and
/// bidirectional overrides are removed. Tabs and line breaks stay; colours (SGR) and carriage returns stay unless
/// switched off. Text may arrive in chunks that split a sequence. For a whole string, use `TerminalText`.
public struct TerminalSanitizer: Sendable {
    private enum State: Sendable {
        case ground, escape, intermediate
        /// After `ESC [`: the parameters so far.
        case csi(String)
        /// Inside OSC, DCS, SOS, PM or APC; `escaped` after an `ESC`, which may start the terminator.
        case string(escaped: Bool)
    }

    private static let parameterLimit = 64
    private var state = State.ground
    /// A colour or attribute kept in the output is still on.
    private var styled = false

    private let keepsColors: Bool
    private let keepsCarriageReturn: Bool

    /// `keepingColors` and `keepingCarriageReturn` default to what a task's own output may use; `TerminalText` turns
    /// both off for text a forge or a model wrote.
    public init(keepingColors: Bool = true, keepingCarriageReturn: Bool = true) {
        keepsColors = keepingColors
        keepsCarriageReturn = keepingCarriageReturn
    }

    public mutating func append(_ chunk: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in chunk.unicodeScalars { consume(scalar, into: &result) }
        return String(result)
    }

    /// What to write when the output has ended: turns off any colour or attribute it left on.
    public mutating func finish() -> String {
        defer { self = TerminalSanitizer(keepingColors: keepsColors, keepingCarriageReturn: keepsCarriageReturn) }
        return styled ? "\u{1B}[0m" : ""
    }

    private mutating func consume(_ scalar: Unicode.Scalar, into result: inout String.UnicodeScalarView) {
        let value = scalar.value
        if case .string(let escaped) = state {
            if escaped, scalar != "\\" {
                state = .escape
            } else {
                switch value {
                case 0x1B: state = .string(escaped: true)
                case 0x07, 0x18, 0x1A, 0x9C,
                    0x5C where escaped:
                    state = .ground
                case 0x0A:
                    // No terminator by the end of the line: do not swallow the rest of the log.
                    state = .ground
                    result.append(scalar)
                default: break
                }
                return
            }
        }
        switch value {
        case 0x09, 0x0A: result.append(scalar)
        case 0x0D: if keepsCarriageReturn { result.append(scalar) }
        case 0x1B: state = .escape
        case 0x18, 0x1A: state = .ground
        case 0..<0x20, 0x7F: break
        case 0x9B: state = .csi("")
        case 0x90, 0x98, 0x9D, 0x9E, 0x9F: state = .string(escaped: false)
        case 0x80...0x9F: state = .ground
        default: printable(scalar, into: &result)
        }
    }

    /// Bidirectional overrides and isolates reorder the text around them (a spoofed name or path).
    private static func isBidiControl(_ value: UInt32) -> Bool {
        (0x202A...0x202E).contains(value) || (0x2066...0x2069).contains(value)
    }

    private mutating func printable(_ scalar: Unicode.Scalar, into result: inout String.UnicodeScalarView) {
        let value = scalar.value
        // U+2028 and U+2029 start a new line in many viewers: a fake row.
        let scalar = value == 0x2028 || value == 0x2029 ? " " : scalar
        switch state {
        case .ground, .string:
            if !Self.isBidiControl(value) { result.append(scalar) }
        case .escape, .intermediate:
            if case .escape = state, scalar == "[" {
                state = .csi("")
            } else if case .escape = state, "]PX^_".unicodeScalars.contains(scalar) {
                state = .string(escaped: false)
            } else if (0x20...0x2F).contains(value) {
                state = .intermediate
            } else {
                state = .ground
                if value > 0x7E, !Self.isBidiControl(value) { result.append(scalar) }
            }
        case .csi(let parameters):
            if (0x20...0x3F).contains(value) {
                // One over the limit marks the sequence as too long to keep.
                if parameters.utf8.count <= Self.parameterLimit { state = .csi(parameters + String(scalar)) }
                return
            }
            state = .ground
            if value > 0x7E {
                if !Self.isBidiControl(value) { result.append(scalar) }
            } else if keepsColors, scalar == "m", parameters.utf8.count <= Self.parameterLimit,
                parameters.allSatisfy({ "0123456789;:".contains($0) })
            {
                result.append(contentsOf: "\u{1B}[\(parameters)m".unicodeScalars)
                styled = !(parameters.isEmpty || parameters == "0")
            }
        }
    }
}
