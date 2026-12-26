import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - Device-code sign-in

/// Signs this Mac in to Kinhin Relay as a machine: get a code, wait while the
/// person approves it in the browser, then claim the machine, which returns
/// its id, name and machine token. Shared by `kinhin auth relay` and the app.
public struct RelayDeviceSignIn: Sendable {
    /// What to show the person while waiting.
    public struct Code: Sendable, Equatable {
        public let userCode: String
        public let verificationURL: URL
    }

    /// The machine the sign-in enrolled.
    public struct SignedIn: Sendable, Equatable {
        /// The server's origin, as the account's `instance`.
        public let server: String
        public let machineID: String
        public let machineName: String
        public let token: String
        public let workspaces: [String]
    }

    let client: RelayClient
    let sleep: @Sendable (Duration) async throws -> Void
    let now: @Sendable () -> ContinuousClock.Instant

    /// The origin an account stores for `server` (nil means the hosted Relay), so a caller can tell whether an
    /// account already names that Relay. Throws for a server that isn't https or loopback http.
    public static func origin(of server: String?) throws -> String {
        try RelayCredentials.server(from: server).absoluteString
    }

    /// `server` nil means `RelayCredentials.defaultServer`.
    public init(server: String? = nil, allowInsecureHTTP: Bool = false) throws {
        try self.init(server: server, allowInsecureHTTP: allowInsecureHTTP, session: nil)
    }

    init(
        server: String?, allowInsecureHTTP: Bool = false, session: URLSession?,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) throws {
        let url = try RelayCredentials.server(from: server, allowInsecureHTTP: allowInsecureHTTP)
        self.client = RelayClient(server: url, session: session)
        self.sleep = sleep
        self.now = now
    }

    /// Runs the whole flow. `onCode` gets the code and link (show them and open
    /// the browser); polling starts once it returns.
    public func run(machineName: String, onCode: @Sendable (Code) async -> Void) async throws -> SignedIn {
        if let range = await client.clientRange(), range.needsUpdate(kinhinVersion.current), let minimum = range.min {
            throw RelayError.updateRequired(minimum: minimum)
        }
        let code = try await client.startDeviceSignIn(machineName: machineName)
        let expires = now() + .milliseconds(Int(code.expiresIn * 1000))
        await onCode(Code(userCode: code.userCode, verificationURL: code.verificationURL))
        var interval = Duration.milliseconds(Int(code.interval * 1000))
        let accessToken: String
        poll: while true {
            guard now() < expires else { throw RelayError.signInExpired }
            try await sleep(interval)
            switch try await client.pollDeviceToken(deviceCode: code.deviceCode) {
            case .approved(let token):
                accessToken = token
                break poll
            case .pending: continue
            case .slowDown: interval += .seconds(5)
            }
        }
        let claimed = try await client.claimMachine(
            accessToken: accessToken, deviceCode: code.deviceCode, os: .macos, arch: RelayPoolMap.hostArch)
        LogRedactor.registerSecret(claimed.token)
        return SignedIn(
            server: client.server.absoluteString, machineID: claimed.machineID, machineName: claimed.machineName,
            token: claimed.token, workspaces: claimed.workspaces)
    }

    /// The name to suggest on the approval page: the Mac's computer name, else its host name.
    public static func defaultMachineName() -> String {
        let name = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        let trimmed = name.hasSuffix(".local") ? String(name.dropLast(".local".count)) : name
        return String(trimmed.trimmingCharacters(in: .whitespaces).prefix(64))
    }
}

// MARK: - Machine settings

/// One Relay account's machine endpoints, for the CLI and the app: which
/// workspaces it takes jobs from, who may send it jobs, its job history,
/// pausing it and sending feedback.
public struct RelayMachineService: Sendable {
    let machine: RelayClient.Machine

    public init(account: AccountConfig, token: String) throws {
        try self.init(account: account, token: token, session: nil)
    }

    init(account: AccountConfig, token: String, session: URLSession?) throws {
        let credentials = try RelayDescriptor.credentials(account: account, token: token)
        machine = RelayClient(server: credentials.server, session: session).machine(token: token)
    }

    /// The machine's settings: sharing, workspaces, caches and local network.
    public func settings() async throws -> RelayMachineSettings { try await machine.settings() }

    public func updateSettings(_ update: RelayMachineSettingsUpdate) async throws -> RelayMachineSettings {
        try await machine.settings(update)
    }

    public func workspaces() async throws -> RelayMachineWorkspaces { try await machine.workspaces() }

    /// Adds or removes one workspace (`id` as the server lists it).
    public func setWorkspace(_ id: String, member: Bool) async throws -> RelayMachineWorkspaces {
        try await machine.workspaces(change: (member, id))
    }

    public func setSharing(_ sharing: RelaySharing) async throws -> RelaySharing {
        try await machine.setSharing(sharing)
    }

    /// Pauses or resumes routing to the machine; true when it is running a job it finishes first.
    @discardableResult
    public func setPaused(_ paused: Bool) async throws -> Bool { try await machine.setPaused(paused) }

    /// A week of jobs as JSON (`{active, jobs, next}`).
    public func jobs(_ query: RelayJobsQuery = RelayJobsQuery()) async throws -> Data { try await machine.jobs(query) }

    /// One job with its steps and failure as JSON, or nil when it did not run here in the last week.
    public func job(id: Int) async throws -> Data? { try await machine.job(id: id) }

    public func sendFeedback(_ message: String, category: String = "other", contact: Bool = true) async throws {
        try await machine.sendFeedback(message: message, category: category, contact: contact)
    }
}

// MARK: - Onboarding

/// What the app's first-run choice offers for Kinhin Relay.
public enum RelayOnboarding {
    /// The one-click deploy of a self-hosted Kinhin Relay. It resolves once
    /// Kinhin Relay is published to the alchemy.new registry.
    public static let selfHostDeployURL = URL(string: "https://alchemy.new/?package=rabinapps/kinhin-relay")
    /// The hosted service, signed in to with the device flow.
    public static let hostedServer = RelayCredentials.defaultServer

    /// The address someone typed for a self-hosted relay, with a scheme: as typed when it has one, otherwise
    /// `http://` for this Mac (`localhost:3000`, `127.0.0.1:3000`) and `https://` for anything else. Plain http
    /// still signs in only to loopback, the same rule `kinhin start --relay` and `KINHIN_RELAY_URL` follow.
    public static func serverAddress(_ typed: String) -> String {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains("://") else { return text }
        let host = URL(string: "http://\(text)")?.host ?? ""
        return (ForgeHTTP.isLoopback(host: host) ? "http://" : "https://") + text
    }

    /// Whether `address` is a Kinhin Relay: an https address (or http on this Mac) whose OpenAPI document
    /// names the kinhin client range. The self-host sheet checks the address with this before it starts a
    /// sign-in.
    public static func isRelay(_ address: String) async -> Bool {
        // An address that is neither https nor loopback http (or not a URL at all) is simply not a relay here.
        guard let server = try? RelayCredentials.server(from: serverAddress(address), allowInsecureHTTP: false)
        else { return false }
        return await RelayClient(server: server).clientRange() != nil
    }
}

/// The machine as `/api/machines/me` describes it.
public struct RelayMachineInfo: Sendable, Equatable {
    public let id: String
    public let name: String
    /// When the hosted trial ends, once the server reports one (`trial {endsAt}`).
    public let trialEndsAt: Date?

    init(json: [String: Any]) {
        let machine = json["machine"] as? [String: Any] ?? json
        id = machine["id"] as? String ?? ""
        name = machine["name"] as? String ?? ""
        let trial = (json["trial"] ?? machine["trial"]) as? [String: Any]
        trialEndsAt = (trial?["endsAt"] as? String).flatMap(Self.parseDate)
    }

    /// An ISO 8601 time, with or without fractional seconds.
    static func parseDate(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    /// Days left in the trial, counting a part day as one (0 once it ended), or nil without a trial.
    public func trialDaysLeft(now: Date = Date()) -> Int? {
        guard let trialEndsAt else { return nil }
        return max(0, Int((trialEndsAt.timeIntervalSince(now) / 86_400).rounded(.up)))
    }
}

extension RelayMachineService {
    /// The machine, with its trial when the server reports one.
    public func info() async throws -> RelayMachineInfo { RelayMachineInfo(json: try await machine.me()) }

    /// This week's jobs, typed; nil when the reply is not a job list.
    public func jobList() async throws -> RelayJobList? { RelayJobList(data: try await jobs()) }
}
