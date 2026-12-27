import Foundation
import KinhinKit

/// `kinhin recipe …`: keeps what an image is made from in a Kinhin Pro workspace, and sets it up on another machine.
/// Everything the commands touch outside their arguments comes in here, so tests can stand in for it.
struct RecipeCommand {
    var configURL = Paths.config
    var stateDirectory = Paths.stateDirectory
    var host = HostFacts.current()
    var environment = ProcessInfo.processInfo.environment
    var tokens = RecipeSession.Tokens()
    var makeClient: (ProServer, String) throws -> RecipeClient = { try RecipeClient(server: $0, token: $1) }
    var makeSignIn: (ProServer) -> ProSignIn = { ProSignIn(relay: $0) }
    /// Shows a page in the browser of the person at this machine; false when it can't.
    var openPage: (URL) -> Bool = { IssueCommand.open($0) }
    /// Whether there is somebody to ask.
    var isInteractive: () -> Bool = { isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1 }
    var answer: () -> String? = { readLine() }
    var readSecret: () -> String? = { readSecretLine() }
    var offerEncryption: () -> Void = { offerTokenEncryption() }
    /// Runs `kinhin image prepare …`.
    var build: ([String]) async throws -> Void = { try await ImageCommand.run($0) }
    /// Runs `docker` or `container`, which hold the finished images.
    var shell: ShellRunning = Shell.processGroup
    var out: (String) -> Void = {
        print($0)
        // Sign-in prints a link and then waits, and a pipe would hold the link back until the command ends.
        fflush(nil)
    }
    var note: (String) -> Void = { warn($0) }

    var history: RecipeHistory { RecipeHistory(stateDirectory: stateDirectory) }

    func run(_ args: [String], subcommand: String?) async throws {
        switch subcommand {
        case "save": try await save(args)
        case "list": try await list(args)
        case "show": try await show(args)
        case "use": try await use(args)
        case "delete": try await delete(args)
        case "login": try await login(args)
        case "logout": try await logout(args)
        default: throw CLIError("usage: kinhin recipe save|list|show|use|delete|login|logout", exit: .usage)
        }
    }

    // MARK: - Arguments

    /// The one NAME a command takes. Values of flags are not mistaken for it.
    func name(in args: [String], for subcommand: String) throws -> String {
        let operands = Self.operands(args, of: subcommand)
        guard let name = operands.first, operands.count == 1 else {
            throw CLIError(
                operands.isEmpty
                    ? "recipe \(subcommand) needs a recipe's name: kinhin recipe \(subcommand) NAME"
                    : "recipe \(subcommand) takes one name, and got \(operands.count)", exit: .usage)
        }
        return name
    }

    static func operands(_ args: [String], of subcommand: String) -> [String] {
        let flags = CommandCatalog.recipe.subcommand(named: subcommand)?.flags ?? []
        let valued = Set(flags.filter { $0.arity == .value }.flatMap(\.names))
        var operands: [String] = []
        var index = 0
        while index < args.count {
            let token = args[index]
            index += 1
            if token == "--" { return operands + args[index...] }
            if valued.contains(token) {
                index += 1
            } else if !token.hasPrefix("-") {
                operands.append(token)
            }
        }
        return operands
    }

    func server(in args: [String]) throws -> ProServer {
        try flag("--server", in: args).map { try ProServer($0) } ?? ProServer()
    }

    func session(_ args: [String]) throws -> RecipeSession {
        let server = try server(in: args)
        let token = try RecipeSession.token(for: server, environment: environment, tokens: tokens)
        return RecipeSession(client: try makeClient(server, token))
    }

    static func version(in args: [String]) throws -> Int? {
        guard let raw = flag("--version", in: args) else { return nil }
        guard let version = Int(raw), version > 0 else {
            throw CLIError("--version takes a version's number, such as 3", exit: .usage)
        }
        return version
    }

    func json(_ value: some Encodable) throws { out(try CLIJSON.string(value)) }

    /// Asks a yes-or-no question whose default is no. Without a terminal `--yes` has to have answered it.
    func confirm(_ question: String, args: [String], action: String) throws -> Bool {
        if hasFlag("--yes", in: args) { return true }
        guard isInteractive() else {
            throw CLIError(
                "there is no terminal to ask at, so nothing was \(action). Add --yes to go ahead", exit: .usage)
        }
        out("\(question) [y/N]")
        let reply = answer()?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        return ["y", "yes"].contains(reply)
    }
}
