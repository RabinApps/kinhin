import Foundation
import KinhinKit

/// Reads one line from stdin. On a terminal the echo is switched off while
/// typing (the prompt promises hidden input) and restored afterwards; piped
/// input is read as-is.
func readSecretLine() -> String? {
    let fd = STDIN_FILENO
    var original = termios()
    let isTerminal = isatty(fd) == 1 && tcgetattr(fd, &original) == 0
    if isTerminal {
        var silent = original
        silent.c_lflag &= ~tcflag_t(ECHO)
        tcsetattr(fd, TCSANOW, &silent)
    }
    defer {
        if isTerminal {
            tcsetattr(fd, TCSANOW, &original)
            print("")  // the Enter keypress was not echoed
        }
    }
    return readBoundedLine {
        let byte = getchar(); return byte == EOF ? nil : UInt8(truncatingIfNeeded: byte)
    }
}

/// The most a secret line may hold (bytes); a token, password or webhook URL is far shorter.
let maxSecretLineBytes = 1_048_576

/// One line (without its newline) from `next`, nil at the end of input or when the line passes `limit`: a stream
/// that never ends its line cannot grow the process without bound.
func readBoundedLine(limit: Int = maxSecretLineBytes, next: () -> UInt8?) -> String? {
    var bytes: [UInt8] = []
    while let byte = next() {
        if byte == UInt8(ascii: "\n") { return String(decoding: bytes, as: UTF8.self) }
        if bytes.count >= limit { return nil }
        bytes.append(byte)
    }
    return bytes.isEmpty ? nil : String(decoding: bytes, as: UTF8.self)
}
