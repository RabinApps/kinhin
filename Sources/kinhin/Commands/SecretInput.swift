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

/// Before a secret is saved on a host without a Keychain: asks whether to encrypt the file it goes into. Asks at a
/// terminal only, and again at the next save after a "no"; a script is told by the save message instead.
func offerTokenEncryption(
    interactive: Bool = isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1,
    needed: () -> Bool = { TokenEncryption.shouldOffer() },
    answer: () -> String? = { readLine() },
    turnOn: () throws -> TokenEncryption.KeyPlace = { try TokenEncryption.turnOn() }
) {
    guard interactive, needed() else { return }
    print("This host has no Keychain: kinhin keeps secrets in a file only you can read.")
    // Written straight to the terminal: `print` holds back a line without its newline.
    fflush(nil)
    FileHandle.standardOutput.write(Data("Encrypt it? kinhin makes the key and uses it by itself. [Y/n] ".utf8))
    // No answer (end of input) is not a yes.
    guard let reply = answer()?.trimmingCharacters(in: .whitespaces).lowercased(), ["", "y", "yes"].contains(reply)
    else { return }
    do {
        switch try turnOn() {
        case .sealed:
            print("key sealed to this host with systemd-creds")
            print("these secrets can't be read on another machine or after a reinstall, so keep your own copy")
        case .file(let url):
            print("key made in \(url.path): back it up apart from the secrets; without it they are lost")
        }
    } catch {
        printError("could not make a key, so the file stays unencrypted: \(error.localizedDescription)")
    }
}
