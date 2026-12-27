import Foundation
import KinhinKit

extension RecipeCommand {
    func login(_ args: [String]) async throws {
        guard Self.operands(args, of: "login").isEmpty else {
            // The word itself is not repeated: it may be a token.
            throw CLIError(
                "recipe login doesn't take a token as an argument, where other programs and your shell's history can "
                    + "see it. Run it without one to sign in with your browser, or pipe a token in with --token-stdin. "
                    + "If you just typed a token, replace it", exit: .usage)
        }
        let server = try server(in: args)
        let fromInput = hasFlag("--token-stdin", in: args)
        let token = try await fromInput ? pipedToken() : browserToken(for: server, args: args)
        // Checked first, so a token that doesn't work never replaces one that does.
        let account = try await makeClient(server, token).account()
        if !fromInput, isInteractive() { offerEncryption() }
        do {
            try tokens.save(token, server)
        } catch {
            throw CLIError("the sign-in works but could not be stored: \(error.localizedDescription)", exit: .auth)
        }
        out("signed in to \(server.origin) as \(account.caller.name); token stored in \(KeychainTokenStore.savedPlace)")
        out(account.workspaces.isEmpty ? "you belong to no workspace yet" : "workspaces:")
        for workspace in account.workspaces {
            out("  \(workspace.id)  \(workspace.name.map { "\($0), " } ?? "")\(workspace.role)")
        }
    }

    private func pipedToken() throws -> String {
        guard let token = readSecret()?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty else {
            throw CLIError("no token entered", exit: .auth)
        }
        return token
    }

    private func browserToken(for server: ProServer, args: [String]) async throws -> String {
        guard let relay = try relay(for: server, args: args) else {
            throw CLIError(
                "kinhin doesn't know which Relay signs people in to \(server.origin). Name it with --relay URL",
                exit: .usage)
        }
        let signIn = makeSignIn(relay)
        let request = try await signIn.start()
        out("To sign in, open this page and check that it shows the code \(request.userCode):")
        out("  \(request.page.absoluteString)")
        // Over SSH there is no terminal of a person at this machine's own screen, but the link works on any other.
        if host.os == .macOS, isInteractive(), environment["SSH_CONNECTION"] == nil { _ = openPage(request.page) }
        out("Waiting for you to approve it there…")
        return try await signIn.token(for: request)
    }

    /// The Relay that signs people in to `server`: the one named, or the public service's own.
    private func relay(for server: ProServer, args: [String]) throws -> ProServer? {
        if let named = flag("--relay", in: args) { return try ProServer(named) }
        return server.origin == ProServer.defaultAddress ? try ProServer(ProSignIn.defaultRelay) : nil
    }

    func logout(_ args: [String]) async throws {
        let server = try server(in: args)
        let relay = try relay(for: server, args: args)
        let stored: String?
        let removed: Bool
        do {
            stored = try tokens.load(server)
            removed = try tokens.delete(server)
        } catch {
            throw CLIError("the token is still stored: \(error.localizedDescription)", exit: .auth)
        }
        out(removed ? "removed the token for \(server.origin)" : "no token was stored for \(server.origin)")
        // The copy here is gone either way; ending the sign-in also stops any other copy.
        if let stored, let relay {
            do {
                if try await !makeSignIn(relay).signOut(stored) {
                    note("the Relay didn't know this token as a sign-in, so there was nothing to end there")
                }
            } catch {
                note(
                    "the sign-in could not be ended at \(relay.origin), so it stays valid until it runs out: "
                        + error.localizedDescription)
            }
        } else if stored != nil {
            note("the sign-in itself stays valid until it runs out; with --relay URL, logout ends it too")
        }
        if RecipeSession.environmentToken(environment) != nil {
            note("\(RecipeSession.tokenVariable) is still set, and is used until you unset it")
        }
    }
}
