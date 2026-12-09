import Security
import XCTest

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

    func testALaterWriteWaitsForATimedOutWrite() {
        // Stands in for a write that landed after its caller gave up: the next write must run after it, so the
        // keychain ends with the later value, and it must still succeed.
        let started = Date()
        let first = KeychainTokenStore.timedWrite(timeout: 0.1) {
            Thread.sleep(forTimeInterval: 0.4)
            return errSecSuccess
        }
        XCTAssertEqual(first, errSecInteractionNotAllowed)
        let second = KeychainTokenStore.timedWrite(timeout: 5) { errSecItemNotFound }
        XCTAssertEqual(second, errSecItemNotFound, "the later write runs, after the abandoned one")
        XCTAssertGreaterThan(Date().timeIntervalSince(started), 0.3, "it waited for the abandoned write to finish")
    }

    func testAWriteAfterOneThatNeverFinishesFailsFast() {
        // A write still stuck on a locked keychain makes later writes fail fast instead of racing it.
        let first = KeychainTokenStore.timedWrite(timeout: 0.05) {
            Thread.sleep(forTimeInterval: 0.6)
            return errSecSuccess
        }
        XCTAssertEqual(first, errSecInteractionNotAllowed)
        let started = Date()
        let second = KeychainTokenStore.timedWrite(timeout: 0.1) { errSecItemNotFound }
        XCTAssertEqual(second, errSecInteractionNotAllowed)
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.3)
    }

}
