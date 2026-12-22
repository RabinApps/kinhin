import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The HTTP plumbing the GitHub, Gitea-family and GitLab clients share: one
/// session configuration and one rule for which failures are worth a retry.
enum ForgeHTTP {
    /// The session a client uses: the injected one (tests stub it), else a
    /// shared session with 30 s per request, 60 s per resource, no HTTP
    /// cache, and no waiting for connectivity (an offline Mac fails fast and retries on
    /// the next poll).
    static func session(_ injected: URLSession?) -> URLSession {
        injected ?? shared
    }

    /// The ceiling on one API response body. Generous for any real listing (a page of runs or jobs is well under 1 MB;
    /// 32 MB leaves room for a very large pipeline payload) while keeping a hostile server from filling memory.
    static let maxResponseBytes = 32 * 1_048_576

    /// Hosts that never leave this machine; plain http to them leaks nothing.
    static func isLoopback(host: String) -> Bool {
        let host = host.lowercased()
        return host == "localhost" || host.hasSuffix(".localhost") || host == "127.0.0.1" || host == "::1"
            || host == "[::1]"
    }

    /// Whether an IPv4 address (host byte order) is this machine's, a private, shared (CGNAT, Tailscale) or
    /// link-local network's, or no unicast address at all.
    static func isPrivateIPv4(_ value: UInt32) -> Bool {
        let first = value >> 24
        let second = (value >> 16) & 0xff
        return first == 0 || first == 10 || first == 127 || first >= 224
            || (first == 100 && (64...127).contains(second)) || (first == 169 && second == 254)
            || (first == 172 && (16...31).contains(second)) || (first == 192 && second == 168)
    }

    /// Whether `host` is plainly on this machine or a private network, as written: a private address, any IPv6
    /// address, a name without a dot or one under a local suffix. A public name that resolves to such an address is
    /// not seen.
    static func isPrivateNetwork(host: String) -> Bool {
        let host = host.lowercased()
        if isLoopback(host: host) || host.contains(":") { return true }
        var address = in_addr()
        if inet_aton(host, &address) != 0 { return isPrivateIPv4(UInt32(bigEndian: address.s_addr)) }
        return !host.contains(".") || [".local", ".lan", ".internal", ".home.arpa"].contains(where: host.hasSuffix)
    }

    /// The scheme rule for a self-hosted instance URL: https always; http only
    /// to loopback or when the account opted in (`allow_insecure_http`).
    static func permitsScheme(of url: URL, allowInsecureHTTP: Bool) -> Bool {
        switch url.scheme?.lowercased() {
        case "https": return true
        case "http": return allowInsecureHTTP || isLoopback(host: url.host ?? "")
        default: return false
        }
    }

    /// The port a URL reaches: the explicit one, else its scheme's default.
    private static func effectivePort(_ url: URL) -> Int? {
        if let port = url.port { return port }
        switch url.scheme?.lowercased() {
        case "https": return 443
        case "http": return 80
        default: return nil
        }
    }

    /// Whether a request may follow a redirect: same host and same port, and never from https down to http.
    /// Credentials ride on the original request's headers (some, like GitLab's `PRIVATE-TOKEN`, are not stripped by
    /// Foundation on a cross-host hop), so a redirect to another host, or to another service on the same host
    /// (`host:9999`), would hand them over. The one port change allowed is the plain upgrade from `http://host` to
    /// `https://host`, where neither URL names a port.
    static func allowsRedirect(from original: URL?, to target: URL?) -> Bool {
        guard let original, let target,
            let fromHost = original.host?.lowercased(), let toHost = target.host?.lowercased(),
            fromHost == toHost
        else { return false }
        let fromScheme = original.scheme?.lowercased()
        let toScheme = target.scheme?.lowercased()
        guard fromScheme == "http" || fromScheme == "https", toScheme == "http" || toScheme == "https" else {
            return false
        }
        let samePort = effectivePort(original) == effectivePort(target)
        let bothDefault = original.port == nil && target.port == nil
        guard samePort || bothDefault else { return false }
        if fromScheme == "https" { return toScheme == "https" }
        return true
    }

    /// Refuses redirects that `allowsRedirect` rejects; the 3xx response then
    /// reaches the client, which reports it as an HTTP error. Also the guard for the
    /// other clients that send credentials or a body (`SameOriginRedirects`).
    final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            if ForgeHTTP.allowsRedirect(from: task.originalRequest?.url, to: request.url) {
                completionHandler(request)
            } else {
                Log.warn("forge", "refused a redirect to a different host or port or a downgrade to http")
                completionHandler(nil)
            }
        }
    }

    /// The `User-Agent` every forge request carries.
    static let userAgent = "Kinhin/1.0"

    /// The session for a long-poll (the scale-set message queue holds a request
    /// open for about 50 s): the injected one, else a session whose timeouts
    /// outlast the server's hold, so a quiet queue is not cut off client-side.
    static func longPollSession(_ injected: URLSession?) -> URLSession {
        injected ?? longPoll
    }

    private static let shared: URLSession = makeSession(requestTimeout: 30, resourceTimeout: 60)
    private static let longPoll: URLSession = makeSession(requestTimeout: 90, resourceTimeout: 120)

    /// A session that refuses unsafe redirects (`RedirectGuard`). `protocolClasses` lets a test stand in for the network.
    static func makeSession(
        requestTimeout: TimeInterval, resourceTimeout: TimeInterval, protocolClasses: [AnyClass]? = nil
    ) -> URLSession {
        let config = URLSessionConfiguration.default
        if let protocolClasses { config.protocolClasses = protocolClasses }
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        #if !os(Linux)  // get-only there, and already false
            config.waitsForConnectivity = false
        #endif
        // Polls must see the forge's current answer: GitHub marks reads
        // max-age=60, which the system cache would serve stale. Revalidation
        // is the clients' own job (GitHub: `ConditionalGetCache`).
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config, delegate: RedirectGuard(), delegateQueue: nil)
    }

    /// A network-layer failure (offline, DNS, timeout) worth another
    /// attempt. A cancelled request is not: cancellation must propagate.
    static func isTransientNetworkError(_ error: Error) -> Bool {
        guard let error = error as? URLError else { return false }
        return error.code != .cancelled
    }

    /// An HTTP status worth another attempt: no usable response (0), rate
    /// limiting (429) or a server error (5xx).
    static func isTransientStatus(_ code: Int) -> Bool {
        code == 0 || code == 429 || code >= 500
    }
}
