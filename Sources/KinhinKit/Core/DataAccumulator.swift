import Foundation
import Synchronization

/// Thread-safe byte accumulator used while draining process pipes.
final class DataAccumulator: Sendable {
    private let data = Mutex(Data())
    private let tailBytes: Int?

    /// With `tailBytes`, only that much of the end is kept (briefly up to twice as much).
    init(tailBytes: Int? = nil) {
        self.tailBytes = tailBytes.map { max(0, $0) }
    }

    func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        data.withLock {
            $0.append(chunk)
            // Trimmed in batches, not on every chunk.
            if let tailBytes, $0.count > tailBytes * 2 { $0 = Data($0.suffix(tailBytes)) }
        }
    }

    var text: String {
        let held = data.withLock { $0 }
        return String(decoding: tailBytes.map { held.suffix($0) } ?? held, as: UTF8.self)
    }
}
