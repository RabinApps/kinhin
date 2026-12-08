import Foundation
import Synchronization

/// Marks the moment an image does not exist: the bake's final swap deletes the old image and then clones the new one
/// into its name, and a runner cloned in between would fail with "image not found".
///
/// The bake holds the gate for that window and a spawn waits for it before it clones. It is per process: the daemon
/// (or the app running the engine) shares one gate between its bakes and its spawns, which covers every rebuild the
/// engine starts itself (`approve`, `auto`). A `kinhin image prepare` in another process cannot reach it.
public final class ImageSwapGate: Sendable {
    public static let shared = ImageSwapGate()

    private let held = Mutex<[String: Int]>([:])

    /// Runs `body` with `image` marked as swapping.
    func holding<T>(_ image: String, _ body: () async throws -> T) async rethrows -> T {
        held.withLock { $0[image, default: 0] += 1 }
        defer {
            held.withLock { held in
                held[image, default: 1] -= 1
                if held[image] == 0 { held.removeValue(forKey: image) }
            }
        }
        return try await body()
    }

    /// Whether `image` is being swapped right now.
    func isSwapping(_ image: String) -> Bool { held.withLock { $0[image] != nil } }

    /// Returns once `image` is not being swapped, or after `timeout` (a swap is a delete and a clone, seconds).
    /// Throws `CancellationError` when the waiting task is cancelled.
    func waitUntilClear(_ image: String, timeout: Duration = .seconds(120)) async throws {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while isSwapping(image), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
