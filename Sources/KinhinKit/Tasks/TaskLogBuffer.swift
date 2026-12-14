import Foundation

/// A run's log, bounded: the first `headBytes` and the last `tailBytes` of the output are kept and the middle is
/// replaced by a marker saying how much was dropped. A chatty task cannot fill the disk, and its start (the command's
/// banner, the first error) and its end (the final error) both survive.
public struct TaskLogBuffer: Sendable, Equatable {
    public static let defaultHeadBytes = 256 * 1_024
    public static let defaultTailBytes = 256 * 1_024

    private let headBytes: Int
    private let tailBytes: Int
    private var head = ""
    private var headCount = 0
    private var tail = ""
    private var tailCount = 0
    /// Bytes thrown away from the middle so far.
    public private(set) var droppedBytes = 0

    public init(headBytes: Int = defaultHeadBytes, tailBytes: Int = defaultTailBytes) {
        self.headBytes = max(0, headBytes)
        self.tailBytes = max(1, tailBytes)
    }

    public mutating func append(_ text: String) {
        var rest = Substring(text)
        if tail.isEmpty, headCount < headBytes {
            // Fill the head a character at a time so a multi-byte character is never split.
            while let character = rest.first, headCount + String(character).utf8.count <= headBytes {
                head.append(character)
                headCount += String(character).utf8.count
                rest = rest.dropFirst()
            }
        }
        guard !rest.isEmpty else { return }
        tail.append(contentsOf: rest)
        tailCount += rest.utf8.count
        // Trim in batches (at twice the cap), not on every append.
        if tailCount > tailBytes * 2 { trimTail() }
    }

    private mutating func trimTail() {
        let cut = Self.cut(tail, dropping: tailCount - tailBytes)
        tail.removeSubrange(..<cut.end)
        tailCount -= cut.bytes
        droppedBytes += cut.bytes
    }

    /// Where the first `count` or more bytes of `text` end, on a character boundary, and how many bytes that is.
    /// Found first and removed once: removing a character at a time moves the rest of the string every time.
    private static func cut(_ text: String, dropping count: Int) -> (end: String.Index, bytes: Int) {
        var end = text.startIndex
        var bytes = 0
        while bytes < count, end < text.endIndex {
            bytes += text[end].utf8.count
            text.formIndex(after: &end)
        }
        return (end, bytes)
    }

    /// The log as it reads: head, a marker when something was dropped, then tail.
    public var text: String {
        let cut = Self.cut(tail, dropping: tailCount - tailBytes)
        let shown = tail[cut.end...]
        let dropped = droppedBytes + cut.bytes
        guard dropped > 0 else { return head + shown }
        return head + "\n… \(dropped) bytes of output omitted …\n" + shown
    }
}
