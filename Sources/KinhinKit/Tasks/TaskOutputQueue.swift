import Foundation

/// A task's output on its way from the process to the log, bounded: the task's script is not trusted, so one that
/// writes faster than its output is read must not fill this Mac's memory. `append` waits while the queue is full,
/// which fills the pipe and holds the writer back. Nothing is dropped, so a secret is never cut by a gap.
///
/// A lock and a condition, not an actor: the producer is a pipe reader's synchronous callback.
final class TaskOutputQueue: @unchecked Sendable {
    static let defaultCapacity = 4 * 1_024 * 1_024
    /// How much of the output the shell itself keeps; the queue is where a task's output is read from.
    static let retainedBytes = 64 * 1_024

    private let capacity: Int
    private let condition = NSCondition()
    // Everything below is read and written only with `condition` locked.
    private var chunks: [String] = []
    private var queuedBytes = 0
    private var isFinished = false
    private var isAbandoned = false
    private var reader: CheckedContinuation<String?, Never>?

    init(capacity: Int = defaultCapacity) {
        self.capacity = max(1, capacity)
    }

    /// The output, for one reader. Cancelling the reader releases a waiting producer and drops the rest.
    var stream: AsyncStream<String> {
        AsyncStream(unfolding: { await self.next() }, onCancel: { self.abandon() })
    }

    /// Blocks the calling thread while the queue is full. Only for a pipe reader, never a task.
    func append(_ chunk: String) {
        condition.lock()
        defer { condition.unlock() }
        while queuedBytes >= capacity, !isAbandoned { condition.wait() }
        enqueue(chunk)
    }

    /// Appends without waiting, for the few lines written after the process ended.
    func appendLast(_ chunk: String) {
        condition.lock()
        defer { condition.unlock() }
        enqueue(chunk)
    }

    func finish() {
        condition.lock()
        isFinished = true
        let waiting = chunks.isEmpty ? reader : nil
        if waiting != nil { reader = nil }
        condition.unlock()
        waiting?.resume(returning: nil)
    }

    /// With `condition` locked.
    private func enqueue(_ chunk: String) {
        guard !chunk.isEmpty, !isAbandoned, !isFinished else { return }
        if let reader {
            self.reader = nil
            reader.resume(returning: chunk)
            return
        }
        chunks.append(chunk)
        queuedBytes += chunk.utf8.count
    }

    private func next() async -> String? {
        await withCheckedContinuation { continuation in
            condition.lock()
            defer { condition.unlock() }
            if !chunks.isEmpty {
                let chunk = chunks.removeFirst()
                queuedBytes -= chunk.utf8.count
                condition.broadcast()
                continuation.resume(returning: chunk)
            } else if isFinished || isAbandoned {
                continuation.resume(returning: nil)
            } else {
                reader = continuation
            }
        }
    }

    private func abandon() {
        condition.lock()
        isAbandoned = true
        chunks = []
        queuedBytes = 0
        let waiting = reader
        reader = nil
        condition.broadcast()
        condition.unlock()
        waiting?.resume(returning: nil)
    }
}
