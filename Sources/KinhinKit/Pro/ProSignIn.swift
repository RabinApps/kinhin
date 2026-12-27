import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Signs a person in to Kinhin Pro through the Relay, which holds their account: they approve a code in a browser, on
/// this machine or another one, and the Relay hands out a token (the device grant, RFC 8628). The token says who they are
/// to Kinhin Pro and opens nothing else on the Relay.
public struct ProSignIn: Sendable {
    /// The Relay of the public service.
    public static let defaultRelay = "https://relay.kinhin.dev"
    private static let clientID = "kinhin-pro"
    private static let maxResponseBytes = 64 * 1024

    /// What the person needs to approve the sign-in.
    public struct Request: Sendable, Equatable {
        /// Shown here and on the page, so the person can tell that they belong together.
        public let userCode: String
        public let page: URL
        let deviceCode: String
        let expiresIn: Double
        let interval: Double
    }

    public let relay: ProServer
    private let session: URLSession
    private let sleep: @Sendable (Double) async throws -> Void

    public init(relay: ProServer) {
        self.init(relay: relay, session: Self.sharedSession) { try await Task.sleep(for: .seconds($0)) }
    }

    init(relay: ProServer, session: URLSession, sleep: @escaping @Sendable (Double) async throws -> Void) {
        self.relay = relay
        self.session = session
        self.sleep = sleep
    }

    private static let sharedSession = RecipeClient.makeSession()

    /// Asks the Relay for a code to approve.
    public func start() async throws -> Request {
        struct Answer: Decodable {
            let device_code: String
            let user_code: String
            let verification_uri_complete: String
            let expires_in: Double
            let interval: Double?
        }
        let (status, data) = try await post("device/code", ["client_id": Self.clientID])
        guard status == 200 else {
            if Self.failure(in: data) == "invalid_client" {
                throw RecipeError.signInFailed("\(relay.origin) doesn't offer sign-in to Kinhin Pro")
            }
            throw RecipeError.signInFailed("\(relay.origin) answered with status \(status). Try again later")
        }
        // Whatever is wrong with the answer, the person can only update or report it.
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data),
            (1...3600).contains(answer.expires_in), (0...60).contains(answer.interval ?? 5),
            !answer.user_code.isEmpty, answer.user_code.utf8.count <= 32,
            answer.user_code.utf8.allSatisfy({ (0x21...0x7E).contains($0) })
        else { throw RecipeError.unexpectedAnswer("it isn't a sign-in this version of kinhin knows. Update kinhin") }
        // The page is opened in a browser, so it has to be the Relay's own.
        guard let page = URL(string: answer.verification_uri_complete), let host = page.host, let scheme = page.scheme,
            // An address that can't be one is refused like another site's.
            let origin = try? ProServer("\(scheme)://\(host)\(page.port.map { ":\($0)" } ?? "")"), origin == relay
        else { throw RecipeError.unexpectedAnswer("its sign-in page is on another site") }
        LogRedactor.registerSecret(answer.device_code)
        return Request(
            userCode: answer.user_code, page: page, deviceCode: answer.device_code, expiresIn: answer.expires_in,
            interval: max(answer.interval ?? 5, 1))
    }

    /// Waits until the person approves `request`, and returns the token. Throws when they refuse or the code runs out.
    public func token(for request: Request) async throws -> String {
        struct Answer: Decodable { let access_token: String }
        let form = [
            "grant_type": "urn:ietf:params:oauth:grant-type:device_code", "device_code": request.deviceCode,
            "client_id": Self.clientID,
        ]
        var interval = request.interval
        var waited = 0.0
        while waited < request.expiresIn {
            try await sleep(interval)
            waited += interval
            let status: Int
            let data: Data
            do {
                (status, data) = try await post("device/token", form)
            } catch RecipeError.unreachable {
                // The person may be approving meanwhile, so a lost connection only costs one turn.
                continue
            }
            if status == 200 {
                // An unreadable answer is reported as one without a token.
                guard let token = try? JSONDecoder().decode(Answer.self, from: data).access_token else {
                    throw RecipeError.unexpectedAnswer("it holds no token")
                }
                try RecipeClient.validate(token: token)
                LogRedactor.registerSecret(token)
                return token
            }
            switch Self.failure(in: data) {
            case "authorization_pending": continue
            case "slow_down": interval += 5
            case "access_denied": throw RecipeError.signInFailed("the sign-in was refused in the browser")
            case "expired_token", "invalid_grant": throw Self.expired
            default:
                guard status >= 500 || status == 429 else {
                    throw RecipeError.signInFailed("\(relay.origin) answered with status \(status)")
                }
            }
        }
        throw Self.expired
    }

    /// Ends the sign-in `token` came from. False when the Relay doesn't count it as one that can be ended here.
    public func signOut(_ token: String) async throws -> Bool {
        try RecipeClient.validate(token: token)
        let (status, _) = try await post("site/sign-out", [:], token: token)
        if (200..<300).contains(status) { return true }
        if status == 401 { return false }
        throw RecipeError.signInFailed("\(relay.origin) answered with status \(status)")
    }

    private static let expired = RecipeError.signInFailed("the code ran out before it was approved. Start again")

    /// The `error` of an OAuth failure.
    private static func failure(in data: Data) -> String? {
        struct Failure: Decodable { let error: String }
        // Another shape is a failure of another kind, which the caller reads by its status.
        return try? JSONDecoder().decode(Failure.self, from: data).error
    }

    private func post(_ path: String, _ body: [String: String], token: String? = nil) async throws -> (Int, Data) {
        var request = URLRequest(url: relay.url.appendingPathComponent("api/auth/\(path)"))
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(ForgeHTTP.userAgent, forHTTPHeaderField: "User-Agent")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        do {
            let (data, response) = try await session.boundedData(for: request, maxBytes: Self.maxResponseBytes)
            guard let http = response as? HTTPURLResponse else {
                throw RecipeError.unexpectedAnswer("it isn't an HTTP answer")
            }
            if (300..<400).contains(http.statusCode) { throw RecipeError.redirected(server: relay.origin) }
            return (http.statusCode, data)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw RecipeError.unreachable(server: relay.origin, reason: error.localizedDescription)
        }
    }
}
