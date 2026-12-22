/// Finds known secrets in raw bytes, in time linear in the text however much their copies overlap.
enum SecretMatcher {
    struct Occurrences {
        /// The bytes covered by whole secrets, overlapping occurrences merged, in order.
        var ranges: [Range<Int>]
        /// Where the earliest secret that has only partly arrived at the end starts; the text's length when none does.
        var partial: Int
    }

    static func occurrences(of secrets: [[UInt8]], in text: [UInt8]) -> Occurrences {
        var found: [Range<Int>] = []
        var partial = text.count
        for secret in secrets where !secret.isEmpty {
            // Knuth-Morris-Pratt: for each prefix, the length of its longest proper prefix that is also its suffix.
            var fallback = [Int](repeating: 0, count: secret.count)
            var length = 0
            for index in 1..<max(1, secret.count) {
                while length > 0, secret[index] != secret[length] { length = fallback[length - 1] }
                if secret[index] == secret[length] { length += 1 }
                fallback[index] = length
            }
            var matched = 0
            for (index, byte) in text.enumerated() {
                while matched > 0, byte != secret[matched] { matched = fallback[matched - 1] }
                if byte == secret[matched] { matched += 1 }
                if matched == secret.count {
                    found.append(index + 1 - matched..<index + 1)
                    matched = fallback[matched - 1]
                }
            }
            if matched > 0 { partial = min(partial, text.count - matched) }
        }
        found.sort { $0.lowerBound < $1.lowerBound }
        var merged: [Range<Int>] = []
        for range in found {
            if let last = merged.last, range.lowerBound < last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return Occurrences(ranges: merged, partial: partial)
    }

    /// Stands for a secret until the redaction rules have run. Digits match every rule's value; the first one occurs
    /// nowhere else in it, so text next to a marker can never make another one.
    static let marker = "90142637185023641708253614072531"

    /// `text` with each range (offsets from its start, ordered and disjoint) replaced by the marker.
    static func marking(_ ranges: [Range<Int>], in text: ArraySlice<UInt8>) -> [UInt8] {
        var result: [UInt8] = []
        var copied = text.startIndex
        for range in ranges {
            result += text[copied..<text.startIndex + range.lowerBound]
            result += Array(marker.utf8)
            copied = text.startIndex + range.upperBound
        }
        result += text[copied...]
        return result
    }
}
