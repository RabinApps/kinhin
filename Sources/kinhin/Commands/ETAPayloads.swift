import Foundation

// MARK: - ETA machine-readable payloads (kinhin eta status|clear|rebuild --json)

/// Machine-readable `kinhin eta status --json` payload: the daemon's ETA store
/// status plus the queue-clear estimate when available.
struct ETAStatusPayload: Codable, Equatable {
    var enabled: Bool
    var storeBuilt: Bool
    var queueClear: QueueClearPayload?
    var error: String?
}

struct QueueClearPayload: Codable, Equatable {
    var samples: Int
    var typicalDurationSeconds: Double?
    var medianDurationSeconds: Double?
    var queueDepth: Int
    var effectiveJobCapacity: Int
    var estimatedClearSeconds: Double?
}

enum ETAActionResult: String, Codable {
    case ok
    case would
}

/// Machine-readable `kinhin eta clear|rebuild --json` payload.
struct ETAActionPayload: Codable, Equatable {
    var action: String
    var result: ETAActionResult
    var message: String
}
