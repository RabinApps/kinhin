import Foundation
import KinhinKit

// MARK: - ETA machine-readable payloads (kinhin eta status|clear|rebuild --json)

/// Machine-readable `kinhin eta status --json` payload: the daemon's ETA store
/// status plus the queue-clear estimate when available.
struct ETAStatusPayload: Codable, Equatable {
    var enabled: Bool
    var storeBuilt: Bool
    var queueClear: QueueClearPayload?
    /// Finished-job samples currently in the store, even below `minSamples`.
    var samples: Int? = nil
    /// Samples needed before an estimate is reported.
    var minSamples: Int? = nil
    /// Days of finished-job history the store samples.
    var lookbackDays: Int? = nil
    var error: String?
}

struct QueueClearPayload: Codable, Equatable {
    var samples: Int
    var typicalDurationSeconds: Double?
    var medianDurationSeconds: Double?
    var queueDepth: Int
    var effectiveJobCapacity: Int
    var estimatedClearSeconds: Double?
    var confidence: ETAConfidence?
}

enum ETAActionResult: String, Codable {
    case ok
    case would
    case nothing
}

/// Machine-readable `kinhin eta clear|rebuild --json` payload.
struct ETAActionPayload: Codable, Equatable {
    var action: String
    var result: ETAActionResult
    var message: String
}
