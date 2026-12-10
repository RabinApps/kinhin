import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - HTTP client

/// Kinhin Relay's HTTP API: the device-code sign-in and machine claim, and the
/// machine's own endpoints (`/api/machines/me/…`) the kinhin-relay CLI calls,
/// authenticated with the machine token as a Bearer header. The token only
/// ever goes to the account's server: redirects to another host are refused
/// by `ForgeHTTP.session`.
struct RelayClient: Sendable {
    /// One answer: the status and the JSON body (nil when the body was not JSON).
    struct Reply: @unchecked Sendable {
        let status: Int
        let json: Any?

        var object: [String: Any] { json as? [String: Any] ?? [:] }

        /// The API's own reason (`{error: {code, message}}` or OAuth's `error_description`), else the status.
        var reason: String {
            if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
                let code = (error["code"] as? String).map { " (\($0))" } ?? ""
                return message.trimmingCharacters(in: CharacterSet(charactersIn: ".")) + code
            }
            if let description = object["error_description"] as? String { return description }
            return "HTTP \(status)"
        }
    }

    let server: URL
    let session: URLSession

    init(server: URL, session: URLSession? = nil) {
        self.server = server
        self.session = ForgeHTTP.session(session)
    }

    /// One request to `server` + `path`. `body` goes as JSON; `bearer` as the Authorization header.
    func call(_ method: String, _ path: String, body: [String: Any]? = nil, bearer: String? = nil) async throws
        -> Reply
    {
        guard let url = URL(string: path, relativeTo: server)?.absoluteURL else {
            throw RelayError.badServer(server.absoluteString + path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        // A job waits on some of these calls (its settings are read when it is claimed): never for long.
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(ForgeHTTP.userAgent, forHTTPHeaderField: "User-Agent")
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ForgeAPIError.nonHTTPResponse(forge: .kinhinRelay) }
        ForgeRequestMetrics.record(forge: .kinhinRelay, status: http.statusCode)
        // A non-JSON body (an HTML error page) reads as no body: the status still says what happened.
        let json = data.isEmpty ? nil : try? JSONSerialization.jsonObject(with: data)
        return Reply(status: http.statusCode, json: json)
    }

    // MARK: - Device-code sign-in

    /// A started device sign-in: what to show the person, and what to poll with.
    struct DeviceCode: Sendable, Equatable {
        let deviceCode: String
        let userCode: String
        /// The approval page, with the code (and the suggested machine name) already filled in.
        let verificationURL: URL
        let expiresIn: TimeInterval
        let interval: TimeInterval
    }

    /// POST /api/auth/device/code.
    func startDeviceSignIn(machineName: String) async throws -> DeviceCode {
        let reply = try await call("POST", "/api/auth/device/code", body: ["client_id": RelayCredentials.clientID])
        guard (200...299).contains(reply.status) else { throw RelayError.signInRefused(reply.reason) }
        let body = reply.object
        func text(_ key: String) -> String? { (body[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        guard let deviceCode = text("device_code"), let userCode = text("user_code"),
            let uri = text("verification_uri_complete") ?? text("verification_uri"),
            let expiresIn = (body["expires_in"] as? NSNumber)?.doubleValue, expiresIn > 0,
            var components = URLComponents(string: uri)
        else { throw RelayError.unexpectedResponse("sign-in code") }
        var items = components.queryItems ?? []
        if !items.contains(where: { $0.name == "user_code" }) {
            items.append(URLQueryItem(name: "user_code", value: userCode))
        }
        items.append(URLQueryItem(name: "name", value: machineName))
        components.queryItems = items
        guard let url = components.url, ["https", "http"].contains(url.scheme?.lowercased() ?? "") else {
            throw RelayError.unexpectedResponse("sign-in link")
        }
        let interval = (body["interval"] as? NSNumber)?.doubleValue ?? 5
        return DeviceCode(
            deviceCode: deviceCode, userCode: userCode, verificationURL: url, expiresIn: expiresIn,
            interval: interval > 0 ? interval : 5)
    }

    /// What one poll of the token endpoint said.
    enum TokenPoll: Equatable, Sendable {
        case approved(accessToken: String)
        /// Not approved yet: poll again after the interval.
        case pending
        /// Poll again, 5 s slower.
        case slowDown
    }

    /// POST /api/auth/device/token once.
    func pollDeviceToken(deviceCode: String) async throws -> TokenPoll {
        let reply: Reply
        do {
            reply = try await call(
                "POST", "/api/auth/device/token",
                body: [
                    "grant_type": "urn:ietf:params:oauth:grant-type:device_code", "device_code": deviceCode,
                    "client_id": RelayCredentials.clientID,
                ])
        } catch let error where ForgeHTTP.isTransientNetworkError(error) {
            // A network blip while the person is in the browser: ask again on the next tick.
            return .pending
        }
        if (200...299).contains(reply.status) {
            guard let token = reply.object["access_token"] as? String, !token.isEmpty else {
                throw RelayError.unexpectedResponse("no access token")
            }
            return .approved(accessToken: token)
        }
        switch reply.object["error"] as? String {
        case "authorization_pending": return .pending
        case "slow_down": return .slowDown
        case "access_denied": throw RelayError.signInDenied
        case "expired_token": throw RelayError.signInExpired
        default:
            if reply.status >= 500 { return .pending }
            throw RelayError.signInRefused(reply.reason)
        }
    }

    /// The machine a claim enrolled.
    struct Claimed: Sendable, Equatable {
        let machineID: String
        let machineName: String
        let token: String
        let workspaces: [String]
    }

    /// POST /api/machines/claim with the approved access token.
    func claimMachine(accessToken: String, deviceCode: String, os: RelayOS, arch: RelayArch) async throws -> Claimed {
        let reply = try await call(
            "POST", "/api/machines/claim",
            body: ["deviceCode": deviceCode, "os": os.rawValue, "arch": arch.rawValue], bearer: accessToken)
        guard (200...299).contains(reply.status) else { throw RelayError.claimFailed(reply.reason) }
        let body = reply.object
        guard let machine = body["machine"] as? [String: Any], let id = machine["id"] as? String,
            let name = machine["name"] as? String, let token = body["token"] as? String, !token.isEmpty
        else { throw RelayError.claimFailed("it sent an unexpected response") }
        return Claimed(machineID: id, machineName: name, token: token, workspaces: Self.workspaceNames(body))
    }

    /// The workspace names in a sign-in or `me` body: the list, or the single one an older server sends.
    static func workspaceNames(_ body: [String: Any]) -> [String] {
        let list = body["workspaces"] as? [[String: Any]] ?? (body["workspace"] as? [String: Any]).map { [$0] } ?? []
        return list.compactMap { $0["name"] as? String }
    }

    // MARK: - Machine endpoints

    /// A machine-token call: 401 is `RelayError.revoked`, 404/405 on an endpoint
    /// an older server lacks is `.unsupported`, any other failure `.failed`.
    func machineCall(
        _ method: String, _ path: String, token: String, body: [String: Any]? = nil, feature: String
    ) async throws -> Reply {
        let reply = try await call(method, path, body: body, bearer: token)
        switch reply.status {
        case 200...299: return reply
        case 401: throw RelayError.revoked
        case 404 where path.hasPrefix("/api/machines/me/jobs/"): return reply
        case 404, 405: throw RelayError.unsupported(feature)
        default: throw RelayError.failed("couldn't \(feature): \(reply.reason)")
        }
    }
}
