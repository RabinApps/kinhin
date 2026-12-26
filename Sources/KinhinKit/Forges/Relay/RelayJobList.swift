import Foundation

/// The week of jobs `GET /api/machines/me/jobs` returns, typed for the app's Jobs card: the active ones first, then
/// the finished ones newest first. Fields the server leaves out stay nil; an entry without an id is skipped.
public struct RelayJobList: Sendable, Equatable {
    public enum State: Sendable, Equatable {
        case waiting, running, succeeded, failed, cancelled
        /// A conclusion this kinhin has no word for (skipped, timed_out, …), as the server spelled it.
        case other(String)
    }

    public struct Entry: Sendable, Equatable, Identifiable {
        public let id: Int
        public let name: String
        public let workflow: String?
        public let repo: String
        public let state: State
        /// The job's page on the forge, when the server sent one.
        public let url: URL?
        public let startedAt: Date?
        public let finishedAt: Date?

        /// How long it ran (finished jobs) or has run so far (running ones, against `now`).
        public func duration(now: Date = Date()) -> TimeInterval? {
            guard let startedAt else { return nil }
            return max(0, (finishedAt ?? now).timeIntervalSince(startedAt))
        }
    }

    public let entries: [Entry]
    /// More, older jobs exist (the server's `next` cursor).
    public let hasMore: Bool

    public init(entries: [Entry], hasMore: Bool = false) {
        self.entries = entries
        self.hasMore = hasMore
    }

    /// Parses the body `RelayMachineService.jobs` returns; nil when it is not a JSON object.
    public init?(data: Data) {
        // Unreadable JSON has no jobs to show; the caller says the list couldn't be read.
        guard let page = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let active = (page["active"] as? [[String: Any]] ?? []).compactMap { Self.entry($0, active: true) }
        let done = (page["jobs"] as? [[String: Any]] ?? []).compactMap { Self.entry($0, active: false) }
        self.init(entries: active + done, hasMore: page["next"] is Int)
    }

    public var runningCount: Int { entries.filter { $0.state == .running || $0.state == .waiting }.count }
    public var finishedCount: Int { entries.count - runningCount }

    private static func entry(_ json: [String: Any], active: Bool) -> Entry? {
        guard let id = (json["id"] as? Int) ?? (json["id"] as? String).flatMap(Int.init) else { return nil }
        let started = date(json["startedAt"])
        let state: State
        if active {
            state = started == nil ? .waiting : .running
        } else {
            switch json["conclusion"] as? String {
            case "success": state = .succeeded
            case "failure": state = .failed
            case "cancelled": state = .cancelled
            case let other?: state = .other(other)
            case nil: state = .other("unknown")
            }
        }
        return Entry(
            id: id, name: json["name"] as? String ?? "job", workflow: json["workflow"] as? String,
            repo: json["repo"] as? String ?? "", state: state, url: (json["url"] as? String).flatMap(URL.init(string:)),
            startedAt: started, finishedAt: date(json["finishedAt"]))
    }

    /// Epoch milliseconds or an ISO 8601 string.
    private static func date(_ value: Any?) -> Date? {
        if let ms = value as? Double { return Date(timeIntervalSince1970: ms / 1000) }
        if let ms = value as? Int { return Date(timeIntervalSince1970: Double(ms) / 1000) }
        guard let text = value as? String else { return nil }
        return RelayMachineInfo.parseDate(text)
    }
}
