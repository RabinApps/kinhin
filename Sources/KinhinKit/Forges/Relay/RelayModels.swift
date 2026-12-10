import Foundation

// MARK: - Credentials

/// One Kinhin Relay machine: the Relay server it connects to, the machine id
/// the server gave it when it was claimed, and its machine token. In
/// `config.yaml` the server is the account's `instance` and the machine id its
/// `scope`; the token lives in the Keychain (`kinhin-relay-pat[:name]`) like
/// every other forge's.
public struct RelayCredentials: Sendable, Equatable {
    /// Where `kinhin auth relay` signs in when no `--server` is given.
    public static let defaultServer = "https://relay.kinhin.dev"
    /// The OAuth client the device-code sign-in names.
    public static let clientID = "kinhin"

    public let server: URL
    public let machineID: String
    public let token: String

    public init(server: URL, machineID: String, token: String) {
        self.server = server
        self.machineID = machineID
        self.token = token
    }

    /// The machine socket: `wss://<server>/api/machines/connect` (`ws://` for a plain-http server).
    var connectURL: URL? {
        guard var components = URLComponents(url: server, resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = components.scheme?.lowercased() == "http" ? "ws" : "wss"
        components.path = "/api/machines/connect"
        components.query = nil
        return components.url
    }

    /// A machine id as the server issues it: non-empty, no slashes or spaces
    /// (it is spliced into nothing, but it is the account's `scope`).
    static func isValidMachineID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 128
            && id.unicodeScalars.allSatisfy {
                CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" || $0 == "."
            }
    }

    /// The server URL an account names, normalized to its origin. Https, or
    /// plain http only to loopback (a local Relay in development) or with
    /// `allow_insecure_http`.
    static func server(from instance: String?, allowInsecureHTTP: Bool = false) throws -> URL {
        let text = instance ?? defaultServer
        guard let url = URL(string: text), let host = url.host, !host.isEmpty,
            ForgeHTTP.permitsScheme(of: url, allowInsecureHTTP: allowInsecureHTTP)
        else { throw RelayError.badServer(text) }
        var components = URLComponents()
        components.scheme = url.scheme?.lowercased()
        components.host = host
        components.port = url.port
        guard let origin = components.url else { throw RelayError.badServer(text) }
        return origin
    }
}

// MARK: - Errors

/// Kinhin Relay's problems that are not plain HTTP statuses.
public enum RelayError: LocalizedError, CategorizedError, Equatable, Sendable {
    /// The account's server is not an https URL (or an http one on this Mac).
    case badServer(String)
    /// The account has no machine id (it was never claimed).
    case badMachineID(String)
    /// The server would not start a device sign-in.
    case signInRefused(String)
    /// The code expired before it was approved in the browser.
    case signInExpired
    /// Someone denied the sign-in in the browser.
    case signInDenied
    /// The sign-in was approved but the server would not enroll this Mac.
    case claimFailed(String)
    /// The server answered with something kinhin cannot read.
    case unexpectedResponse(String)
    /// The machine token is unknown or the machine was removed (HTTP 401 / close 4001).
    case revoked
    /// The server does not offer this yet (404/405 on a newer endpoint).
    case unsupported(String)
    /// Another kinhin (or the kinhin-relay CLI) connected as this machine (close 4002).
    case replaced
    /// The gateway rejected the machine's frames or Hello (a protocol problem).
    case rejected(String)
    /// The server needs a newer kinhin (`x-clients` minimum or an `upgrade_required` item).
    case updateRequired(minimum: String)
    /// A request failed for a reason the server stated.
    case failed(String)

    /// Sign-in and token problems are `.auth`; a bad server URL is `.config`; the rest are `.runtime`.
    public var category: ErrorCategory {
        switch self {
        case .badServer, .badMachineID: return .config
        case .signInRefused, .signInExpired, .signInDenied, .claimFailed, .revoked, .replaced: return .auth
        case .unexpectedResponse, .unsupported, .rejected, .failed, .updateRequired: return .runtime
        }
    }

    public var errorDescription: String? {
        switch self {
        case .badServer(let text):
            return
                "'\(text)' is not a Kinhin Relay server URL: use https://… (for example \(RelayCredentials.defaultServer)), "
                + "or http://localhost:… for a relay on this Mac"
        case .badMachineID(let id):
            return "'\(id)' is not a Kinhin Relay machine id. Sign this Mac in again: kinhin auth relay"
        case .signInRefused(let why):
            return "Kinhin Relay would not start a sign-in: \(why)"
        case .signInExpired:
            return "The sign-in code expired before it was approved. Run kinhin auth relay again."
        case .signInDenied:
            return "The sign-in was denied in the browser."
        case .claimFailed(let why):
            return "Kinhin Relay approved the sign-in but would not enroll this Mac: \(why)"
        case .unexpectedResponse(let what):
            return "Kinhin Relay sent an unexpected response (\(what))"
        case .revoked:
            return "Kinhin Relay no longer accepts this Mac's machine token (it was removed or its token revoked). "
                + "Sign it in again: kinhin auth relay"
        case .unsupported(let what):
            return "This Kinhin Relay server doesn't support \(what) yet"
        case .replaced:
            return "Another program connected to Kinhin Relay as this machine, so kinhin stepped aside. "
                + "Stop the kinhin-relay CLI or the Kinhin Relay app on this Mac."
        case .rejected(let why):
            return "Kinhin Relay rejected this Mac's connection: \(why)"
        case .updateRequired(let minimum):
            return "Kinhin Relay needs kinhin \(minimum) or later; this is \(kinhinVersion.current). "
                + "Update kinhin (Check for Updates… in the app, or rerun install.sh) to take Relay jobs again."
        case .failed(let why):
            return "Kinhin Relay: \(why)"
        }
    }
}
