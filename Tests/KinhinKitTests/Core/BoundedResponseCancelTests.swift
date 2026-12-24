import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Engines stop with requests in flight, which cancels them. On Linux, a request cancelled just as it was answered
/// could stop the process for good (the cancel and the answer each waited for the other) or end it ("a task that in not
/// in the registry"). Every cancelled request must end, answered or cancelled.
final class BoundedResponseCancelTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    func testRequestsCancelledAroundTheirAnswerAllEnd() async throws {
        StubProtocol.handler = { _ in (200, Data("{}".utf8), [:]) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let request = URLRequest(url: try XCTUnwrap(URL(string: "https://stub.invalid/cancel")))
        var answered = 0
        for round in 0..<2_000 {
            let call = Task { try await session.boundedData(for: request, maxBytes: 1024) }
            // Cancel at different moments: before the request starts, while it is answered, and well after.
            switch round % 4 {
            case 0: break
            case 1: await Task.yield()
            case 2:
                await Task.yield()
                await Task.yield()
            default: try await Task.sleep(for: .milliseconds(1))
            }
            call.cancel()
            if (try? await call.value) != nil { answered += 1 }
        }
        // Positive control: the stub answered, so cancels came around and after answers, the cases that stopped Linux.
        XCTAssertGreaterThan(answered, 0)
    }
}
