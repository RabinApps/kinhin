import Foundation

#if canImport(Security)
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
        /// timeout writes a result nobody reads; the item may still land, and
        /// a retry's update then finds it.
        static func timedSecItemCall(
            timeout: TimeInterval = 5,
            _ operation: @escaping @Sendable () -> OSStatus
        ) -> OSStatus {
            let result = Locked<OSStatus?>(nil)
            let worker = Thread {
                // Run the call outside the lock: the caller polls `result`, and
                // holding the lock across a blocked call would freeze it too.
                let status = operation()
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

        /// `SecItemUpdate` with the fail-fast timeout above.
        static func secItemUpdate(_ query: CFDictionary, _ attributes: CFDictionary) -> OSStatus {
            let query = ImmutableSecItemQuery(dictionary: query)
            let attributes = ImmutableSecItemQuery(dictionary: attributes)
            return timedSecItemCall { SecItemUpdate(query.dictionary, attributes.dictionary) }
        }

        /// `SecItemAdd` with the fail-fast timeout above.
        static func secItemAdd(_ item: CFDictionary) -> OSStatus {
            let item = ImmutableSecItemQuery(dictionary: item)
            return timedSecItemCall { SecItemAdd(item.dictionary, nil) }
        }

        /// `SecItemCopyMatching` with the fail-fast timeout above. A timed-out
        /// call reports `errSecInteractionNotAllowed` and no item, like a locked
        /// keychain that cannot answer a prompt. With the prompt allowed
        /// (repair), the timeout bounds how long the caller waits: a prompt the
        /// user answers late still lands on the worker, and its answer is simply
        /// never read — the user sees one unexplained prompt with no effect. The
        /// repair flow re-verifies in a new process, so that orphaned answer can
        /// never be mistaken for lasting access.
        static func secItemCopyMatching(_ query: CFDictionary, timeout: TimeInterval = 5) -> (OSStatus, CFTypeRef?) {
            let query = ImmutableSecItemQuery(dictionary: query)
            let result = Locked<ImmutableSecItemResult?>(nil)
            let worker = Thread {
                var item: CFTypeRef?
                let status = SecItemCopyMatching(query.dictionary, &item)
                let captured = item.map(ImmutableSecItemResult.ItemBox.init(value:))
                result.withLock { $0 = ImmutableSecItemResult(status: status, item: captured) }
            }
            worker.start()
            let deadline = Date().addingTimeInterval(timeout)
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

        /// `SecItemDelete` with the fail-fast timeout above. Returns the status so
        /// callers can surface a stuck/locked keychain instead of reporting success.
        static func secItemDelete(_ query: CFDictionary) -> OSStatus {
            let query = ImmutableSecItemQuery(dictionary: query)
            return timedSecItemCall { SecItemDelete(query.dictionary) }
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
#endif
