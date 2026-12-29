import Foundation

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin

/// One machine in a recipe test: its own config, state and tokens, and a service it may share with another one.
final class RecipeCommandHarness {
    let directory: URL
    let service: FakeRecipeService
    var host: HostFacts
    var environment: [String: String] = [:]
    var tokens: [String: String] = [ProServer.defaultAddress: "test-token-123456"]
    /// What is typed at the prompts, in order. Without any, there is no terminal.
    var answers: [String] = []
    var secret: String?
    var relay = FakeSignInRelay()
    let images = FakeImageShell()
    private(set) var opened: [URL] = []
    private(set) var output: [String] = []
    private(set) var notes: [String] = []
    private(set) var builds: [[String]] = []
    /// The tokens clients were made with, by server.
    private(set) var used: [String] = []

    var configURL: URL { directory.appendingPathComponent("config.yaml") }
    var state: URL { directory.appendingPathComponent("state") }
    var printed: String { output.joined(separator: "\n") }

    init(service: FakeRecipeService = FakeRecipeService(), host: HostFacts = .macOS(), config: String? = nil) throws {
        self.service = service
        self.host = host
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("recipe-cli-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try config?.write(to: configURL, atomically: true, encoding: .utf8)
    }

    func remove() throws { try FileManager.default.removeItem(at: directory) }

    /// Writes a setup script and returns its path.
    func script(_ text: String, named name: String = "setup.sh") throws -> String {
        let url = directory.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    /// Runs `kinhin recipe …` through the resolver, as the binary does.
    func run(_ args: String...) async throws {
        output = []
        notes = []
        let invocation = try CommandResolver.resolve(["recipe"] + args)
        try await command().run(invocation.rest, subcommand: invocation.subcommand)
    }

    /// The error of a run that has to fail.
    func failure(_ args: String...) async -> Error? {
        output = []
        notes = []
        do {
            let invocation = try CommandResolver.resolve(["recipe"] + args)
            try await command().run(invocation.rest, subcommand: invocation.subcommand)
            return nil
        } catch { return error }
    }

    private func command() -> RecipeCommand {
        RecipeCommand(
            configURL: configURL, stateDirectory: state, host: host, environment: environment,
            tokens: .init(
                load: { self.tokens[$0.origin] }, save: { self.tokens[$1.origin] = $0 },
                delete: { self.tokens.removeValue(forKey: $0.origin) != nil }),
            makeClient: {
                self.used.append("\($0.origin) \($1)")
                return try self.service.client($0, $1)
            },
            makeSignIn: { self.relay.signIn($0) },
            openPage: {
                self.opened.append($0)
                return true
            },
            isInteractive: { !self.answers.isEmpty },
            answer: { self.answers.isEmpty ? nil : self.answers.removeFirst() }, readSecret: { self.secret },
            offerEncryption: {}, build: { self.builds.append($0) }, shell: images, out: { self.output.append($0) },
            note: { self.notes.append($0) })
    }

    /// Every file below the state directory.
    func stateFiles() -> [String] {
        (FileManager.default.enumerator(atPath: state.path)?.allObjects as? [String] ?? []).sorted()
    }
}
