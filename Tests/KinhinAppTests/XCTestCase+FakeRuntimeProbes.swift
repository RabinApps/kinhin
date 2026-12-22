import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

extension XCTestCase {
    /// Until this test ends, models and windows built from now on see every `tart`, `container` and `docker`
    /// command fail, instead of running the Mac's own tools (which `TestSandbox` stops the process for).
    @MainActor
    func useFakeRuntimeProbes() {
        let shell = FakeShell()
        shell.failAll = "no runtime tools in unit tests"
        RuntimeProbes.shell = shell
        addTeardownBlock { @MainActor in RuntimeProbes.shell = Shell() }
    }
}
