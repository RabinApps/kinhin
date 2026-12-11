import Foundation
import Synchronization

/// Thread-safe byte accumulator used while draining process pipes.
final class DataAccumulator: Sendable {
    private let data = Mutex(Data())
    private let limit: Int?

    /// - Parameter limit: the most bytes to keep; the rest of the stream is dropped. `nil` keeps everything.
    init(limit: Int? = nil) {
        self.limit = limit
    }

    func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        data.withLock { data in
            guard let limit else { return data.append(chunk) }
            let room = limit - data.count
            if room > 0 { data.append(chunk.prefix(room)) }
        }
    }

    var text: String {
        String(decoding: data.withLock { $0 }, as: UTF8.self)
    }
}
