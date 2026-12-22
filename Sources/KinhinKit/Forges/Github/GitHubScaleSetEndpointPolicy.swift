import Foundation

/// Which hosts may receive a scale-set credential. The Actions service URL comes back from GitHub's
/// registration exchange and the message-queue URL from the session reply; both are server-supplied,
/// and each is sent a bearer token, so a hostile or compromised reply must not be able to aim that
/// token at an unrelated host. A service URL must be https, carry no userinfo, use the default port
/// and name a DNS host (no IP literal). On github.com the host must sit under GitHub's own domains;
/// on an enterprise instance the admin calls never leave the instance's API host. A message-queue URL
/// must pass the same shape check and sit under GitHub's domains or, on an enterprise instance, under
/// the instance host.
enum GitHubScaleSetEndpointPolicy {
    /// Domains that serve github.com's Actions runtime (`pipelines*.actions.githubusercontent.com`).
    private static let githubDomains = ["actions.githubusercontent.com", "github.com"]

    /// The lower-cased host of `url` when it has an acceptable shape, else nil.
    static func checkedHost(of url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme?.lowercased() == "https",
            components.user == nil, components.password == nil,
            components.port == nil || components.port == 443,
            let host = components.host?.lowercased(), !host.isEmpty,
            !isIPLiteral(host),
            !components.path.split(separator: "/").contains("..")
        else { return nil }
        return host
    }

    /// True when `url` is an acceptable Actions service URL for these credentials.
    static func permitsServiceURL(_ url: URL, credentials: GitHubCredentials) -> Bool {
        guard let host = checkedHost(of: url) else { return false }
        // Enterprise admin calls stay on the instance's API host and adopt only the path prefix, so
        // the exchanged host never receives a credential there.
        if credentials.isEnterprise { return true }
        return isTrusted(host: host, instanceHost: nil)
    }

    /// True when `queue` may receive the message-queue token.
    static func permitsQueueURL(_ queue: URL, credentials: GitHubCredentials) -> Bool {
        guard let host = checkedHost(of: queue) else { return false }
        let instanceHost = credentials.instance.flatMap { URL(string: $0)?.host?.lowercased() }
        return isTrusted(host: host, instanceHost: instanceHost)
    }

    /// A path segment that is safe to splice into a request path: letters, digits, `-`, `_`, nothing else.
    static func isSafeSegment(_ value: String) -> Bool {
        !value.isEmpty
            && value.utf8.allSatisfy { byte in
                (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
                    || byte == 0x2D || byte == 0x5F
            }
    }

    private static func isTrusted(host: String, instanceHost: String?) -> Bool {
        var roots = githubDomains
        if let instanceHost { roots.append(instanceHost.lowercased()) }
        return roots.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func isIPLiteral(_ host: String) -> Bool {
        if host.contains(":") || host.hasPrefix("[") { return true }
        // A dotted quad, or a bare number / hex form some resolvers read as an address.
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        return labels.allSatisfy { !$0.isEmpty && ($0.allSatisfy(\.isNumber) || $0.lowercased().hasPrefix("0x")) }
    }
}
