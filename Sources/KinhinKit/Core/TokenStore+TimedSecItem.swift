import Foundation
import Security

// MARK: - Fail-fast SecItem calls

extension KeychainTokenStore {
    /// Runs a SecItem call on a worker thread, returning
    /// `errSecInteractionNotAllowed` when it does not finish within
    /// `timeout` instead of blocking forever.
    ///
    /// `kSecUseAuthenticationUIFail` (see `TokenStore.swift`) covers the
    /// item's ACL prompt, but a locked login keychain still blocks writes
    /// when nobody can answer the unlock prompt — a headless CI runner
    /// hangs in `SecItemAdd` until the job watchdog kills it. (Verified
    /// against a locked throwaway keychain: reads and updates to a missing
    /// item returned at once, `SecItemAdd` never returned.) Callers already
    /// treat `errSecInteractionNotAllowed` as "keychain not writable here",
    /// so a timed-out call fails exactly like an answered-no prompt.
    ///
    /// The save API is synchronous and cannot await a detached task, and
    /// `DispatchQueue`/`DispatchSemaphore` are banned by
    /// `scripts/rules-lint.sh`, so the caller polls the `Locked` result on
    /// a short sleep until the deadline. A call that finishes after the
    /// timeout writes a result nobody reads; `onFinish` reports that the
    /// worker is done so a later write can reconcile it (see `timedWrite`).
    static func timedSecItemCall(
        timeout: TimeInterval = 5,
        _ operation: @escaping @Sendable () -> OSStatus,
        onFinish: (@Sendable () -> Void)? = nil
    ) -> OSStatus {
        let result = Locked<OSStatus?>(nil)
        let worker = Thread {
            // Run the call outside the lock: the caller polls `result`, and
            // holding the lock across a blocked call would freeze it too.
            let status = operation()
            // The keychain already holds the new state, so a later write may go before this result is published.
            onFinish?()
            result.withLock { $0 = status }
        }
        worker.start()
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let status = result.withLock({ $0 }) {
                return status
            }
            if Date() >= deadline {
                return errSecInteractionNotAllowed
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    /// Shared by every token write, so one add, update or delete runs at a time.
    static let writeGate = KeychainWriteGate()

    /// A write (add, update or delete) with the fail-fast timeout above, ordered after any earlier write that timed
    /// out.
    ///
    /// The caller of a timed-out write throws and skips `fleet.rotate`, so the keychain and the running fleet can
    /// disagree if that write lands later. A later write therefore waits for it (up to its own deadline) and then
    /// runs: a late value is overwritten by the later one, and the fleet is rotated from the save that is in the
    /// keychain. A write that never finishes keeps the gate shut, so later writes fail fast like it did instead of
    /// racing it.
    static func timedWrite(timeout: TimeInterval = 5, _ operation: @escaping @Sendable () -> OSStatus) -> OSStatus {
        guard writeGate.take(timeout: timeout) else { return errSecInteractionNotAllowed }
        return timedSecItemCall(timeout: timeout, operation) {
            writeGate.release()
        }
    }

    /// Whether a write that timed out has since landed with `expectedToken`.
    ///
    /// A timed-out SecItem call keeps running on its worker and may still land. Waiting the worker out and then
    /// re-reading the item tells the caller which side of the timeout the write ended on: the token it meant to
    /// store is stored, so its caller goes on exactly as if the save had answered in time (including the fleet
    /// rotation that follows a save). A different stored token means a later write won, and the caller must still
    /// fail rather than claim a save the Keychain holds in someone else's shape. A worker that never finishes
    /// keeps the wait bounded, and the caller fails as it already did.
    static func timedOutWriteLanded(
        expectedToken: String, timeout: TimeInterval = 10, load: () throws -> String?
    ) -> Bool {
        guard writeGate.waitUntilFree(timeout: timeout) else { return false }
        // A failed re-read cannot confirm the token landed, so it counts as not landed (the caller still throws).
        return (try? load()) == expectedToken
    }

    /// Stores `token` in an item: update it, or add it when the item is missing.
    ///
    /// A write that times out may still land on its worker. Reconciling it here (see `timedOutWriteLanded`) makes
    /// the save succeed exactly when the Keychain ends up holding our token, so the fleet rotation that follows a
    /// save still runs and the Keychain and the fleet agree. A different stored token — a later write won — and a
    /// token that never landed both throw, as before.
    static func upsert(token: String, accountName: String, query: [String: Any], attributes: [String: Any]) throws {
        let update = secItemUpdate(query as CFDictionary, attributes as CFDictionary)
        switch update {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var add = query
            for (key, value) in attributes { add[key] = value }
            let addStatus = secItemAdd(add as CFDictionary)
            if addStatus == errSecSuccess { return }
            if addStatus == errSecInteractionNotAllowed, saveLanded(token, accountName: accountName) { return }
            throw TokenError.unhandled(addStatus)
        default:
            if update == errSecInteractionNotAllowed, saveLanded(token, accountName: accountName) { return }
            throw TokenError.unhandled(update)
        }
    }

    /// Whether the Keychain now holds `token` for this account item, waiting out a write that timed out first.
    private static func saveLanded(_ token: String, accountName: String) -> Bool {
        timedOutWriteLanded(expectedToken: token) { try loadStoredValue(from: service, account: accountName) }
    }

    /// `SecItemUpdate` with the fail-fast timeout above.
    static func secItemUpdate(_ query: CFDictionary, _ attributes: CFDictionary) -> OSStatus {
        let query = ImmutableSecItemQuery(dictionary: query)
        let attributes = ImmutableSecItemQuery(dictionary: attributes)
        return timedWrite { SecItemUpdate(query.dictionary, attributes.dictionary) }
    }

    /// `SecItemAdd` with the fail-fast timeout above.
    static func secItemAdd(_ item: CFDictionary) -> OSStatus {
        let item = ImmutableSecItemQuery(dictionary: item)
        return timedWrite { SecItemAdd(item.dictionary, nil) }
    }

    /// `SecItemCopyMatching` with the fail-fast timeout above. A timed-out
    /// call reports `errSecInteractionNotAllowed` and no item, like a locked
    /// keychain that cannot answer a prompt.
    static func secItemCopyMatching(_ query: CFDictionary) -> (OSStatus, CFTypeRef?) {
        let query = ImmutableSecItemQuery(dictionary: query)
        let result = Locked<ImmutableSecItemResult?>(nil)
        let worker = Thread {
            var item: CFTypeRef?
            let status = SecItemCopyMatching(query.dictionary, &item)
            let captured = item.map(ImmutableSecItemResult.ItemBox.init(value:))
            result.withLock { $0 = ImmutableSecItemResult(status: status, item: captured) }
        }
        worker.start()
        let deadline = Date().addingTimeInterval(5)
        while true {
            if let value = result.withLock({ $0 }) {
                return (value.status, value.item?.value)
            }
            if Date() >= deadline {
                return (errSecInteractionNotAllowed, nil)
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    /// `SecItemDelete` with the fail-fast timeout above, ordered after any earlier write like the others. Returns the
    /// status so callers can surface a stuck/locked keychain instead of reporting success.
    static func secItemDelete(_ query: CFDictionary) -> OSStatus {
        let query = ImmutableSecItemQuery(dictionary: query)
        return timedWrite { SecItemDelete(query.dictionary) }
    }
}

/// A query dictionary that is safe to hand to the timed worker thread:
/// call sites build it fresh and never mutate it after passing it in, and
/// the SecItem call only reads it. `CFDictionary` has no `Sendable`
/// conformance of its own.
private struct ImmutableSecItemQuery: @unchecked Sendable {
    let dictionary: CFDictionary
}

/// The result of a timed `SecItemCopyMatching`: the status and the returned
/// item (when any). `CFTypeRef` has no `Sendable` conformance, but the
/// worker produces the item and stops touching it before it publishes the box.
private struct ImmutableSecItemResult: @unchecked Sendable {
    struct ItemBox: @unchecked Sendable {
        let value: CFTypeRef
    }

    let status: OSStatus
    let item: ItemBox?
}
