import Foundation
import Synchronization

@testable import KinhinKit

/// The Relay's sign-in routes, behind `StubProtocol`: each path below `/api/auth/` gives its answers in order, then 500.
final class FakeSignInRelay: Sendable {
    typealias Answers = [String: [(Int, String)]]

    private struct State {
        var answers: Answers
        var requests: [String] = []
    }

    private let state: Mutex<State>

    init(_ answers: Answers = [:]) { state = Mutex(State(answers: answers)) }

    /// Host, path and Authorization header of every request.
    var requests: [String] { state.withLock { $0.requests } }

    func signIn(_ relay: ProServer) -> ProSignIn {
        StubProtocol.handler = { [self] request in
            let path = request.url?.path.replacingOccurrences(of: "/api/auth/", with: "") ?? ""
            let header = request.value(forHTTPHeaderField: "Authorization") ?? ""
            return state.withLock { state in
                state.requests.append("\(request.url?.host ?? "") \(path) \(header)")
                guard let answer = state.answers[path]?.first else { return (500, Data(), [:]) }
                state.answers[path]?.removeFirst()
                return (answer.0, Data(answer.1.utf8), [:])
            }
        }
        return ProSignIn(
            relay: relay, session: RecipeClient.makeSession(protocolClasses: [StubProtocol.self]), sleep: { _ in })
    }
}
