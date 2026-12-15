import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A closure that is the value of a `Mutex` itself gets one more wrapper on every read, until calling it overflows the
/// stack. The seams that keep a closure under a lock must not grow that way.
final class LockedClosureTests: XCTestCase {
    func testTheProcessLaunchHookCanBeCheckedAnyNumberOfTimes() {
        // The test sandbox's hook is installed, and lets a process with no executable through. A thread with a small
        // stack, as the cooperative pool's are: 20,000 reads of a hook that grew would overflow it.
        let done = expectation(description: "checked")
        let thread = Thread {
            let process = Process()
            for _ in 0..<20_000 { ProcessLaunchGuard.check(process) }
            done.fulfill()
        }
        thread.stackSize = 512 * 1024
        thread.start()
        wait(for: [done], timeout: 60)
    }

    #if DEBUG
        func testReadingTheEnvironmentProviderDoesNotDeepenItsCalls() {
            let original = KeychainTokenStore.environmentProvider
            defer { KeychainTokenStore.environmentProvider = original }
            KeychainTokenStore.environmentProvider = { ["depth": "\(Thread.callStackReturnAddresses.count)"] }

            let first = KeychainTokenStore.environmentProvider()
            for _ in 0..<100 { _ = KeychainTokenStore.environmentProvider }

            // Not inside the assertion, whose own frames would count.
            let later = KeychainTokenStore.environmentProvider()
            XCTAssertEqual(later, first)
        }
    #endif
}
