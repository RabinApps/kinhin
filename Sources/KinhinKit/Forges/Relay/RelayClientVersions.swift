import Foundation

/// The kinhin versions a Relay server accepts, from `x-clients.kinhin` in its
/// OpenAPI file (`/api/openapi.json`). Read at sign-in and before each connect.
struct RelayClientRange: Sendable, Equatable {
    var min: String?
    var max: String?

    /// The range in an OpenAPI document: `info.x-clients` (also read at the top level).
    init?(openAPI document: Any?) {
        guard let root = document as? [String: Any] else { return nil }
        let clients = (root["info"] as? [String: Any])?["x-clients"] ?? root["x-clients"]
        guard let entry = (clients as? [String: Any])?[RelayProtocol.clientName] as? [String: Any] else { return nil }
        self.min = entry["min"] as? String
        self.max = entry["max"] as? String
    }

    init(min: String?, max: String?) {
        self.min = min
        self.max = max
    }

    /// Whether `version` is below the minimum (an unreadable version is never below).
    func needsUpdate(_ version: String) -> Bool {
        guard let min, let order = RelayVersion.compare(version, min) else { return false }
        return order == .orderedAscending
    }

    /// Whether `version` is newer than the server knows (it may still work; kinhin only warns).
    func isNewerThanServer(_ version: String) -> Bool {
        guard let max, let order = RelayVersion.compare(version, max) else { return false }
        return order == .orderedDescending
    }
}

/// Semantic-version ordering for `0.0.1-beta-9` style versions: the numeric
/// core first, then a pre-release sorts before its release, then pre-release
/// parts compare numerically where both are numbers.
enum RelayVersion {
    static func compare(_ a: String, _ b: String) -> ComparisonResult? {
        guard let left = parse(a), let right = parse(b) else { return nil }
        for index in 0..<Swift.max(left.core.count, right.core.count) {
            let x = index < left.core.count ? left.core[index] : 0
            let y = index < right.core.count ? right.core[index] : 0
            if x != y { return x < y ? .orderedAscending : .orderedDescending }
        }
        switch (left.pre.isEmpty, right.pre.isEmpty) {
        case (true, true): return .orderedSame
        case (true, false): return .orderedDescending
        case (false, true): return .orderedAscending
        case (false, false): break
        }
        for (x, y) in zip(left.pre, right.pre) where x != y {
            if let m = Int(x), let n = Int(y) { return m < n ? .orderedAscending : .orderedDescending }
            return x < y ? .orderedAscending : .orderedDescending
        }
        if left.pre.count == right.pre.count { return .orderedSame }
        return left.pre.count < right.pre.count ? .orderedAscending : .orderedDescending
    }

    private static func parse(_ text: String) -> (core: [Int], pre: [String])? {
        let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let split = trimmed.split(separator: "-", maxSplits: 1).map(String.init)
        guard let coreText = split.first else { return nil }
        // "1.x" (a whole major line, as x-clients writes its max) reads x as the highest number.
        let core = coreText.split(separator: ".").map { $0 == "x" || $0 == "*" ? Int.max : Int($0) }
        guard !core.isEmpty, core.allSatisfy({ $0 != nil }) else { return nil }
        let pre = split.count > 1 ? split[1].split(whereSeparator: { $0 == "." || $0 == "-" }).map(String.init) : []
        return (core.compactMap { $0 }, pre)
    }
}

extension RelayClient {
    /// GET /api/openapi.json → the kinhin versions the server accepts, or nil
    /// when it doesn't say (or can't be read: the check never blocks on its own failure).
    func clientRange() async -> RelayClientRange? {
        // An unreachable or unreadable OpenAPI file means "no stated range"; the socket reports real outages.
        guard let reply = try? await call("GET", "/api/openapi.json"), (200...299).contains(reply.status) else {
            return nil
        }
        return RelayClientRange(openAPI: reply.json)
    }
}
