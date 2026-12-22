import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Answers with the digest a registry currently serves for an image
/// reference (the `sha256:…` part). Injectable seam for the pin flow —
/// `RegistryDigestResolver` is the production implementation.
public protocol DigestResolving: Sendable {
    func resolveDigest(_ reference: String) async throws -> String
}

/// Resolves an OCI image reference to the digest the registry currently
/// serves for it, so a `base_image:` can be pinned to the reproducible
/// `ref@sha256:…` form (`kinhin image digest ghcr.io/cirruslabs/ubuntu:latest`).
///
/// Speaks the Docker Registry HTTP API v2 with the anonymous-pull flow
/// (token → HEAD manifest) — enough for the public Cirrus Labs images and
/// any other public registry; private registries need credentials kinhin
/// deliberately never handles (the tart CLI already supports `@sha256:`
/// references natively).
public struct RegistryDigestResolver: DigestResolving, Sendable {
    /// The registry API root for the reference's host. ghcr.io serves both
    /// the API and the token endpoint on the same host.
    let session: URLSession
    /// The ceiling on one answer (tests lower it).
    var maxResponseBytes = ForgeHTTP.maxResponseBytes

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            self.session = Self.makeSession()
        }
    }

    /// The production session: refuses redirects to another host or port and https-to-http downgrades
    /// (`ForgeHTTP.RedirectGuard`), so the bearer token never follows a manifest redirect elsewhere.
    static func makeSession(protocolClasses: [AnyClass]? = nil) -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        if let protocolClasses { config.protocolClasses = protocolClasses }
        return URLSession(configuration: config, delegate: ForgeHTTP.RedirectGuard(), delegateQueue: nil)
    }

    // MARK: - Reference parsing

    struct Reference {
        /// The host that serves `/v2/` (for Docker Hub that is `registry-1.docker.io`, not `docker.io`).
        let host: String
        let repository: String
        let tag: String
        /// Where the anonymous pull token comes from and the `service` it is minted for. ghcr.io and most registries
        /// serve `/token` on the registry host; Docker Hub has its own authorization host.
        var tokenHost: String
        var service: String

        init(host: String, repository: String, tag: String, tokenHost: String? = nil, service: String? = nil) {
            self.host = host
            self.repository = repository
            self.tag = tag
            self.tokenHost = tokenHost ?? host
            self.service = service ?? host
        }
    }

    /// Splits `ghcr.io/cirruslabs/ubuntu:latest` into host, repository, and
    /// tag (default `latest`, like docker). The pinned form (`…@sha256:…`)
    /// has nothing to resolve and is rejected here — resolvers are for
    /// discovering digests, not re-reading them.
    static func parse(_ reference: String) throws -> Reference {
        guard !reference.contains("@") else {
            throw ImageError.malformedVersionFeed(
                feed: reference, reason: "already digest-pinned — there is nothing to resolve")
        }
        let parts = reference.split(separator: ":", maxSplits: 1).map(String.init)
        let hostAndRepo: String
        let tag: String
        if parts.count == 2 {
            hostAndRepo = parts[0]
            tag = parts[1]
        } else {
            hostAndRepo = reference
            tag = "latest"
        }
        guard !hostAndRepo.isEmpty, !tag.isEmpty else {
            throw ImageError.malformedVersionFeed(feed: reference, reason: "expected <registry>/<repo>:<tag>")
        }
        // Like docker: the first component is a registry only when it looks like a host (a dot, a port or
        // `localhost`). Anything else is a Docker Hub name, so `ubuntu` is `library/ubuntu` and `acme/app` is
        // `acme/app`, both on Docker Hub.
        let components = hostAndRepo.split(separator: "/", maxSplits: 1).map(String.init)
        if components.count == 2, isHost(components[0]), !isDockerHub(components[0]) {
            return Reference(host: components[0], repository: components[1], tag: tag)
        }
        var repository = components.count == 2 && isDockerHub(components[0]) ? components[1] : hostAndRepo
        if !repository.contains("/") { repository = "library/\(repository)" }
        return Reference(
            host: "registry-1.docker.io", repository: repository, tag: tag, tokenHost: "auth.docker.io",
            service: "registry.docker.io")
    }

    private static func isHost(_ component: String) -> Bool {
        component.contains(".") || component.contains(":") || component == "localhost"
    }

    private static func isDockerHub(_ component: String) -> Bool {
        ["docker.io", "index.docker.io", "registry-1.docker.io"].contains(component)
    }

    // MARK: - Resolution

    /// The `sha256:…` digest the registry currently serves for `reference`.
    /// Throws `ImageError.malformedVersionFeed` for an unreachable registry
    /// or an unusable answer (feed: the reference, reason: what failed) —
    /// the same error family the runner-version feeds use.
    public func resolveDigest(_ reference: String) async throws -> String {
        let ref = try Self.parse(reference)
        let token = try await anonymousToken(ref)
        return try await manifestDigest(host: ref.host, repository: ref.repository, tag: ref.tag, token: token)
    }

    /// Every manifest media type a tag can point at. A registry answers 404 for
    /// a tag whose manifest type is not listed, and Cirrus Labs images are
    /// plain OCI image manifests, not indexes, so an index-only Accept header
    /// finds nothing.
    static let manifestAccept = [
        "application/vnd.oci.image.index.v1+json",
        "application/vnd.oci.image.manifest.v1+json",
        "application/vnd.docker.distribution.manifest.list.v2+json",
        "application/vnd.docker.distribution.manifest.v2+json",
    ].joined(separator: ", ")

    /// `GET /token` on ghcr.io mints a short-lived anonymous pull token
    /// scoped to the repository. Docker Hub mints it at auth.docker.io/token.
    private func anonymousToken(_ ref: Reference) async throws -> String {
        let host = ref.host
        let repository = ref.repository
        guard
            let url = URL(
                string:
                    "https://\(ref.tokenHost)/token?service=\(ref.service)&scope=repository:\(repository):pull")
        else {
            throw ImageError.malformedVersionFeed(feed: host, reason: "token URL did not parse")
        }
        struct Payload: Decodable { let token: String }
        // Every registry-side failure is surfaced as the resolver's error
        // family, with the *user's reference* as the feed — callers match on
        // ImageError and the messages name what they asked about.
        let data: Data
        let status: Int
        do {
            (data, status) = try await get(url: url, accept: nil)
        } catch {
            throw ImageError.malformedVersionFeed(
                feed: "\(host)/\(repository)",
                reason: "token endpoint unreachable: \(error.localizedDescription)")
        }
        guard (200...299).contains(status) else {
            throw ImageError.malformedVersionFeed(
                feed: "\(host)/\(repository)", reason: "token endpoint answered HTTP \(status)")
        }
        // An undecodable token reply throws below with the same "no token" reason.
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data), !payload.token.isEmpty else {
            throw ImageError.malformedVersionFeed(
                feed: "\(host)/\(repository)", reason: "token endpoint returned no token")
        }
        return payload.token
    }

    /// `HEAD /v2/<repo>/manifests/<tag>` with the token; the `Docker-Content-Digest`
    /// response header carries the digest. HEAD keeps the (potentially
    /// multi-hundred-MB) manifest body and its layers out of the transfer.
    private func manifestDigest(host: String, repository: String, tag: String, token: String) async throws -> String {
        guard let url = URL(string: "https://\(host)/v2/\(repository)/manifests/\(tag)") else {
            throw ImageError.malformedVersionFeed(feed: "\(host)/\(repository)", reason: "manifest URL did not parse")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(Self.manifestAccept, forHTTPHeaderField: "Accept")
        request.setValue("Kinhin/1.0", forHTTPHeaderField: "User-Agent")
        let (_, response) = try await session.boundedData(for: request, maxBytes: maxResponseBytes)
        guard let http = response as? HTTPURLResponse else {
            throw ImageError.malformedVersionFeed(
                feed: "\(host)/\(repository):\(tag)", reason: "registry answer was not HTTP")
        }
        // 401 and 403 after an anonymous token mean there is no public image by this name (kinhin never authenticates),
        // so say that instead of reporting an unusable answer. A 404 stays a failure: the repository exists, the tag may not.
        if http.statusCode == 401 || http.statusCode == 403 {
            throw ImageError.notOnRegistry(reference: "\(host)/\(repository):\(tag)", host: host)
        }
        guard (200...299).contains(http.statusCode) else {
            throw ImageError.malformedVersionFeed(
                feed: "\(host)/\(repository):\(tag)", reason: "registry answered HTTP \(http.statusCode)")
        }
        if let digest = http.value(forHTTPHeaderField: "Docker-Content-Digest"), digest.hasPrefix("sha256:") {
            return digest
        }
        throw ImageError.malformedVersionFeed(
            feed: "\(host)/\(repository):\(tag)", reason: "registry did not report a Docker-Content-Digest header")
    }

    /// Transport-only fetch: returns the body and status. Only transport
    /// failures throw — callers decide what a status means for their stage.
    private func get(url: URL, accept: String?) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        if let accept { request.setValue(accept, forHTTPHeaderField: "Accept") }
        request.setValue("Kinhin/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.boundedData(for: request, maxBytes: maxResponseBytes)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http.statusCode)
    }
}
