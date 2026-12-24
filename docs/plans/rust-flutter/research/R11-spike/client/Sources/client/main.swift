// Times the Swift Gitea client's public calls against a live server and prints one JSON object of milliseconds.
// Usage: client <instance> <owner/repo> <token file> <iterations>
import Foundation
import KinhinKit

let arguments = CommandLine.arguments
guard arguments.count == 5, let iterations = Int(arguments[4]) else {
    print("usage: client <instance> <owner/repo> <token file> <iterations>")
    exit(2)
}
let token = try String(contentsOfFile: arguments[3], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
let client = GiteaClient(
    credentials: GiteaCredentials(
        token: token, scope: arguments[2], instance: arguments[1], allowInsecureHTTP: true))

func time(_ count: Int, _ call: () async throws -> Void) async throws -> [Double] {
    var samples: [Double] = []
    for _ in 0..<count {
        let elapsed = try await ContinuousClock().measure { try await call() }
        samples.append(Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15)
    }
    return samples
}

// The first call pays for the session and the connection, so it is reported on its own.
var results = ["first call (version)": try await time(1) { _ = try await client.serverVersion() }]
results["version"] = try await time(iterations) { _ = try await client.serverVersion() }
results["registration token"] = try await time(iterations) { _ = try await client.fetchRegistrationToken() }
results["list runners"] = try await time(iterations) { _ = try await client.listRunners() }
results["list 201 repositories (5 pages)"] = try await time(iterations / 10) {
    _ = try await client.listRepositories()
}
print(String(decoding: try JSONEncoder().encode(results), as: UTF8.self))
