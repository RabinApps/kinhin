import XCTest

#if canImport(Security)
    import Security

    @testable import KinhinKit

    /// The fail-fast wrapper around `SecItemAdd`/`SecItemUpdate`
    /// (`TokenStore+TimedSecItem.swift`): on a locked keychain those calls
    /// block on an unlock prompt nobody can answer, which hung CI until the
    /// watchdog killed it. The wrapper must turn the block into
    /// `errSecInteractionNotAllowed`, the status callers already handle as
    /// "keychain not writable here".
    final class KeychainTimedCallTests: XCTestCase {
        func testReturnsTheCallsStatusWhenItFinishesInTime() {
            let status = KeychainTokenStore.timedSecItemCall(timeout: 5) { errSecItemNotFound }
            XCTAssertEqual(status, errSecItemNotFound)
        }

        func testReturnsInteractionNotAllowedWhenTheCallBlocks() {
            // Stands in for a SecItem call blocked on a locked keychain: the
            // status arrives long after the deadline, so the wrapper answers
            // with errSecInteractionNotAllowed instead of waiting for it.
            let started = Date()
            let status = KeychainTokenStore.timedSecItemCall(timeout: 0.2) {
                Thread.sleep(forTimeInterval: 10)
                return errSecSuccess
            }
            XCTAssertEqual(status, errSecInteractionNotAllowed)
            XCTAssertLessThan(Date().timeIntervalSince(started), 10)
        }
    }
#endif
