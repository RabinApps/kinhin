// It signs in with an RSA key from Security, so macOS only.
#if canImport(Security)
    import Foundation
    import Security

    /// Agent records made through the API alone (no agent process, no VM), and what their own credential may do. A job can
    /// read its agent's credential, so this is what a hostile job could do with it.
    extension AzureDevOpsFixture {
        /// An agent record and the OAuth access token its stored credential yields, as `Agent.Listener` gets it.
        public struct ProbeAgent: Sendable {
            public let id: Int
            public let name: String
            public let accessToken: String
            /// Seconds the access token says it lasts.
            public let tokenLifetime: Int?
            fileprivate let key: AgentKey
            fileprivate let client: String
            fileprivate let endpoint: String
        }

        public enum ProbeCaller: Sendable {
            /// The account's PAT: the control that shows a call is well-formed.
            case administrator
            case agent(ProbeAgent)
        }

        /// The session and message endpoints are not in the public REST reference, so they may want the preview suffix.
        private static let version = "api-version=7.0-preview"

        /// Registers an enabled agent that advertises `capability` (and any in `also`), and signs in as it.
        public func makeProbeAgent(name: String, capability: String, also: [String] = []) async throws -> ProbeAgent {
            let key = try AgentKey()
            rememberAgent(name)
            let response = try await probe(
                "POST", "agents", as: .administrator,
                body: try Http.encode(agentBody(name, capabilities: [capability] + also, key: key)))
            guard response.ok, let agent = response.json as? [String: Any], let id = agent["id"] as? Int else {
                throw E2EError.failed("creating the probe agent failed: \(response.status) \(response.text)")
            }
            do {
                guard let authorization = agent["authorization"] as? [String: Any],
                    let client = authorization["clientId"] as? String,
                    let endpoint = authorization["authorizationUrl"] as? String
                else { throw E2EError.failed("the new agent carries no authorization") }
                let answer = try await Self.signIn(key: key, client: client, endpoint: endpoint)
                guard let token = answer.token else {
                    throw E2EError.failed("signing in as the probe agent failed: \(answer.status)")
                }
                return ProbeAgent(
                    id: id, name: name, accessToken: token, tokenLifetime: answer.lifetime, key: key, client: client,
                    endpoint: endpoint)
            } catch {
                _ = try? await probe("DELETE", "agents/\(id)", as: .administrator)
                throw error
            }
        }

        /// An enabled agent record that never comes online and carries `demands` as capabilities, so that Azure queues a
        /// job with those demands instead of failing it at once (docs/forges/azuredevops.md, "Empty pools"). kinhin never
        /// makes one, and never reaps one it has not seen online. `stop` removes it with the suite's other agents.
        public func addPlaceholder(for demands: [String]) async throws {
            let name = "ke2e-placeholder-\(UUID().uuidString.prefix(8).lowercased())"
            rememberAgent(name)
            let response = try await probe(
                "POST", "agents", as: .administrator,
                body: try Http.encode(agentBody(name, capabilities: demands, key: AgentKey())))
            guard response.ok else {
                throw E2EError.failed("adding a placeholder agent failed: \(response.status) \(response.text)")
            }
        }

        /// Tries to register another agent. A created one is deleted again.
        public func addAgent(as caller: ProbeCaller, name: String) async throws -> Int {
            let body = try Http.encode(agentBody(name, capabilities: ["kinhin_probe"], key: AgentKey()))
            rememberAgent(name)
            let response = try await probe("POST", "agents", as: caller, body: body)
            if response.ok, let id = (response.json as? [String: Any])?["id"] as? Int {
                _ = try await probe("DELETE", "agents/\(id)", as: .administrator)
            }
            return response.status
        }

        public func deleteAgent(_ id: Int, as caller: ProbeCaller) async throws -> Int {
            try await probe("DELETE", "agents/\(id)", as: caller).status
        }

        public func setAgent(_ id: Int, enabled: Bool, as caller: ProbeCaller) async throws -> Int {
            try await probe("PATCH", "agents/\(id)", as: caller, body: try Http.encode(["id": id, "enabled": enabled]))
                .status
        }

        public func agentIsEnabled(_ id: Int) async throws -> Bool? {
            let response = try await probe("GET", "agents/\(id)", as: .administrator)
            return (response.json as? [String: Any])?["enabled"] as? Bool
        }

        /// Deletes an agent this suite made, retrying while Azure still counts a job against it. Says so if it stays.
        public func removeProbeAgent(_ agent: ProbeAgent) async -> Bool {
            let deadline = Date().addingTimeInterval(360)
            var last = "no answer"
            repeat {
                if let status = try? await deleteAgent(agent.id, as: .administrator) {
                    if (200..<300).contains(status) || status == 404 { return true }
                    last = "\(status)"
                }
                try? await Task.sleep(for: .seconds(5))
            } while Date() < deadline
            print("[azure] could not delete \(agent.name) (\(last)); delete it in the pool's settings")
            return false
        }

        /// The agent of an instance named in `log` (this lane's own) that holds a job now. Never another agent of the pool:
        /// the caller disables it, and a run that was interrupted can leave one that still holds a lost job.
        public func busyAgent(in log: String) async throws -> Int? {
            let response = try await probe("GET", "agents", as: .administrator, query: "includeAssignedRequest=true")
            guard let agents = (response.json as? [String: Any])?["value"] as? [[String: Any]] else { return nil }
            return agents.first {
                guard $0["assignedRequest"] is [String: Any], let name = $0["name"] as? String else { return false }
                return name.hasPrefix(Instances.ownPrefix) && log.contains("[\(name)]")
            }?["id"] as? Int
        }

        /// An agent in `log` whose instance is gone while Azure still has a job on it: that job will never finish.
        public func lostAgent(in log: String) async throws -> String? {
            let response = try await probe("GET", "agents", as: .administrator, query: "includeAssignedRequest=true")
            let agents = (response.json as? [String: Any])?["value"] as? [[String: Any]] ?? []
            return agents.lazy.compactMap { agent -> String? in
                guard agent["assignedRequest"] is [String: Any], let name = agent["name"] as? String else { return nil }
                return log.contains("[\(name)] VM deleted") ? name : nil
            }.first
        }

        /// Signs in again with the agent's stored credential, as a job that copied it could. The HTTP status.
        public func signInAgain(_ agent: ProbeAgent) async throws -> Int {
            try await Self.signIn(key: agent.key, client: agent.client, endpoint: agent.endpoint).status
        }

        private static func signIn(key: AgentKey, client: String, endpoint: String) async throws -> (
            status: Int, token: String?, lifetime: Int?
        ) {
            let form = [
                "grant_type=client_credentials",
                "client_assertion_type=urn%3Aietf%3Aparams%3Aoauth%3Aclient-assertion-type%3Ajwt-bearer",
                "client_assertion=\(try key.assertion(client: client, audience: endpoint))",
            ].joined(separator: "&")
            let answer = try await Http.request(
                "POST", endpoint, headers: ["Content-Type": "application/x-www-form-urlencoded"], body: Data(form.utf8))
            let object = answer.ok ? answer.json as? [String: Any] : nil
            let lifetime = (object?["expires_in"] as? NSNumber)?.intValue ?? Int(object?["expires_in"] as? String ?? "")
            return (answer.status, object?["access_token"] as? String, lifetime)
        }

        /// The key a session's job messages are encrypted under. `encrypted`: it is itself locked to an agent's RSA key.
        public struct SessionKey: Sendable {
            let value: Data
            public let encrypted: Bool
        }

        public struct JobMessage: Sendable {
            let body: String
            let iv: Data?
        }

        /// Opens a listener session for agent `id` with `caller`'s credential.
        public func openSession(
            id: Int, name: String, as caller: ProbeCaller, owner: String = "kinhin-probe"
        ) async throws -> (status: Int, session: String?, key: SessionKey?) {
            let body: [String: Any] = [
                "ownerName": owner,
                "agent": ["id": id, "name": name, "version": Self.agentVersion] as [String: Any],
            ]
            let response = try await probe("POST", "sessions", as: caller, body: try Http.encode(body))
            guard response.ok, let object = response.json as? [String: Any] else { return (response.status, nil, nil) }
            var key: SessionKey?
            if let found = object["encryptionKey"] as? [String: Any], let text = found["value"] as? String,
                let value = Data(base64Encoded: text), !value.isEmpty
            {
                key = SessionKey(value: value, encrypted: found["encrypted"] as? Bool ?? false)
            }
            return (response.status, object["sessionId"] as? String, key)
        }

        /// The job as `agent` can read it with its own key, or nil when it cannot.
        public nonisolated func readJob(_ job: JobMessage, sessionKey: SessionKey?, as agent: ProbeAgent) -> String? {
            guard let iv = job.iv, !iv.isEmpty, let sessionKey else { return job.body }
            let key =
                sessionKey.encrypted
                ? AzureMessageCipher.sessionKey(sessionKey.value, privateKey: agent.key.key) : sessionKey.value
            guard let key, let body = Data(base64Encoded: job.body) else { return nil }
            return AzureMessageCipher.decrypt(body, key: key, iv: iv).map { String(decoding: $0, as: UTF8.self) }
        }

        /// Polls `session` once, which the server may hold open for 50 seconds. The HTTP status.
        public func pollOnce(session: String, as caller: ProbeCaller) async throws -> Int {
            try await probe("GET", "messages", as: caller, query: "sessionId=\(session)").status
        }

        public func closeSession(_ session: String, as caller: ProbeCaller) async {
            _ = try? await probe("DELETE", "sessions/\(session)", as: caller)
        }

        /// Whether the server hands `session` a job within `seconds`. Throws when a poll is refused, which is no answer.
        public func receivesJob(session: String, as caller: ProbeCaller, seconds: TimeInterval) async throws -> Bool {
            try await nextJob(session: session, as: caller, seconds: seconds) != nil
        }

        public func nextJob(session: String, as caller: ProbeCaller, seconds: TimeInterval) async throws -> JobMessage?
        {
            let deadline = Date().addingTimeInterval(seconds)
            var last = ""
            repeat {
                let response = try await probe("GET", "messages", as: caller, query: "sessionId=\(session)\(last)")
                guard response.ok else {
                    throw E2EError.failed("polling for a job failed: \(response.status) \(response.text)")
                }
                guard let message = response.json as? [String: Any] else { continue }
                if (message["messageType"] as? String)?.contains("JobRequest") == true {
                    return JobMessage(
                        body: message["body"] as? String ?? "",
                        iv: (message["iv"] as? String).flatMap { Data(base64Encoded: $0) })
                }
                if let id = message["messageId"] as? Int { last = "&lastMessageId=\(id)" }
            } while Date() < deadline
            return nil
        }

        private static let agentVersion = "4.260.0"

        private func agentBody(_ name: String, capabilities: [String], key: AgentKey) -> [String: Any] {
            var advertised = ["Agent.Version": Self.agentVersion, "Agent.Name": name]
            for capability in capabilities {
                // A demand as a job spells it: `name`, or `name -equals value`.
                let parts = capability.components(separatedBy: " -equals ")
                advertised[parts[0]] = parts.count == 2 ? parts[1] : "true"
            }
            return [
                "name": name, "version": Self.agentVersion, "maxParallelism": 1, "enabled": true,
                "systemCapabilities": advertised,
                "authorization": ["publicKey": ["exponent": key.exponent, "modulus": key.modulus]],
            ]
        }

        private func probe(
            _ method: String, _ path: String, as caller: ProbeCaller, query: String? = nil, body: Data? = nil
        ) async throws -> Http.Response {
            let path = "/_apis/distributedtask/pools/\(poolID)/\(path)"
            switch caller {
            case .administrator:
                return try await call(method, path, at: organizationURL, query: query, body: body)
            case .agent(let agent):
                // A message poll is held open by the server for up to 50 seconds.
                let suffix = [query, Self.version].compactMap { $0 }.joined(separator: "&")
                return try await Http.request(
                    method, "\(organizationURL)\(path)?\(suffix)",
                    headers: ["Authorization": "Bearer \(agent.accessToken)"], body: body, timeout: 90)
            }
        }
    }

    /// The RSA key an agent signs in with.
    private struct AgentKey: @unchecked Sendable {
        let key: SecKey
        let modulus: String
        let exponent: String

        init() throws {
            let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048]
            guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, nil),
                let publicKey = SecKeyCopyPublicKey(key),
                let der = SecKeyCopyExternalRepresentation(publicKey, nil) as Data?
            else { throw E2EError.failed("could not make an RSA key") }
            self.key = key
            // PKCS#1: SEQUENCE { INTEGER modulus, INTEGER exponent }.
            var bytes = Array(der)[...]
            _ = try Self.header(&bytes, tag: 0x30)
            modulus = try Self.integer(&bytes)
            exponent = try Self.integer(&bytes)
        }

        /// The signed JWT that proves the key to the token endpoint.
        func assertion(client: String, audience: String) throws -> String {
            let now = Int(Date().timeIntervalSince1970)
            let claims: [String: Any] = [
                "iss": client, "sub": client, "aud": audience, "jti": UUID().uuidString, "nbf": now - 30,
                "exp": now + 240,
            ]
            let input = try [["typ": "JWT", "alg": "RS256"], claims].map { Self.base64URL(try Http.encode($0)) }
                .joined(separator: ".")
            guard
                let signature = SecKeyCreateSignature(
                    key, .rsaSignatureMessagePKCS1v15SHA256, Data(input.utf8) as CFData, nil) as Data?
            else { throw E2EError.failed("could not sign the agent's assertion") }
            return "\(input).\(Self.base64URL(signature))"
        }

        private static func header(_ bytes: inout ArraySlice<UInt8>, tag: UInt8) throws -> Int {
            guard bytes.popFirst() == tag, let first = bytes.popFirst() else { throw E2EError.failed("bad RSA key") }
            guard first & 0x80 != 0 else { return Int(first) }
            var length = 0
            for _ in 0..<(first & 0x7f) {
                guard let byte = bytes.popFirst() else { throw E2EError.failed("bad RSA key") }
                length = length << 8 | Int(byte)
            }
            return length
        }

        private static func integer(_ bytes: inout ArraySlice<UInt8>) throws -> String {
            let length = try header(&bytes, tag: 0x02)
            guard bytes.count >= length else { throw E2EError.failed("bad RSA key") }
            defer { bytes = bytes.dropFirst(length) }
            return Data(bytes.prefix(length).drop { $0 == 0 }).base64EncodedString()
        }

        private static func base64URL(_ data: Data) -> String {
            data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
    }
#endif
