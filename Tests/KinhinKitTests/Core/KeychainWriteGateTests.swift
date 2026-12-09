import XCTest

@testable import KinhinKit

/// `KeychainWriteGate` lets one keychain write run at a time.
///
/// The tests hold the gate open and let a second caller try in a known window, instead of starting threads together
/// and hoping to hit a race.
final class KeychainWriteGateTests: XCTestCase {
    func testOnlyOneCallerTakesTheGateAtATime() {
        let gate = KeychainWriteGate()
        XCTAssertTrue(gate.take(timeout: 1))
        XCTAssertFalse(gate.take(timeout: 0.05), "a held gate refuses a second caller")
        gate.release()
        XCTAssertTrue(gate.take(timeout: 0.05), "a released gate lets the next caller in")
    }

    func testASecondCallerIsRefusedBetweenTheCheckAndTheSet() {
        // `inside` runs on the holder's thread under the gate's lock, between the check and the set. If those were
        // two steps, the second caller below would find the gate free and take it.
        let gate = KeychainWriteGate()
        let secondTook = Locked<Bool?>(nil)
        let holderTook = gate.take(timeout: 5) {
            Thread {
                // Take the gate before touching `secondTook`: holding that lock while waiting on the gate would
                // deadlock against the holder's poll below.
                let took = gate.take(timeout: 0.2)
                secondTook.withLock { $0 = took }
            }.start()
            // Give the second caller time to reach the gate while the holder is still inside this window.
            let reached = Date().addingTimeInterval(0.3)
            while secondTook.withLock({ $0 }) == nil && Date() < reached {
                Thread.sleep(forTimeInterval: 0.005)
            }
        }
        XCTAssertTrue(holderTook, "the first caller takes the gate")
        let deadline = Date().addingTimeInterval(5)
        while secondTook.withLock({ $0 }) == nil && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.005)
        }
        XCTAssertEqual(
            secondTook.withLock { $0 }, false,
            "the second caller must wait for the gate, not take it between the check and the set")
    }
}
