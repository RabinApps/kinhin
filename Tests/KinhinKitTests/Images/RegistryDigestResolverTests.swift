import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The registry digest resolver: reference parsing, and the anonymous-token
/// → HEAD-manifest flow against a URLProtocol-stubbed registry. The digest
/// answer is what `base_image:` pinning and `kinhin image digest` stand on.
final class RegistryDigestResolverTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeResolver() -> RegistryDigestResolver {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return RegistryDigestResolver(session: URLSession(configuration: config))
    }

    private static let digest = "sha256:\(String(repeating: "9f", count: 32))"

    /// The whole anonymous flow: the token endpoint is hit first, then the
    /// manifest HEAD, and the digest comes from the response header.
    func testResolveDigestMintsATokenThenHeadsTheManifest() async throws {
        let manifestPaths = Locked<[String]>([])
        let authHeaders = Locked<[String]>([])
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/token" {
                return (200, Data(#"{"token":"anon-123"}"#.utf8), [:])
            }
            if path == "/v2/cirruslabs/ubuntu/manifests/latest" {
                authHeaders.withLock { $0.append(request.value(forHTTPHeaderField: "Authorization") ?? "") }
                manifestPaths.withLock { $0.append(request.httpMethod ?? "?") }
                var headers: [String: String] = [:]
                headers["Docker-Content-Digest"] = Self.digest
                return (200, Data(), headers)
            }
            return (404, Data(), [:])
        }

        let digest = try await makeResolver().resolveDigest("ghcr.io/cirruslabs/ubuntu:latest")
        XCTAssertEqual(digest, Self.digest)
        XCTAssertEqual(manifestPaths.withLock { $0 }, ["HEAD"], "the manifest is probed with HEAD, not GET")
        XCTAssertEqual(
            authHeaders.withLock { $0 }, ["Bearer anon-123"], "the anonymous token authorizes the manifest HEAD")
    }

    /// The token request names the reference's own registry as its `service`, not a fixed ghcr.io.
    func testTokenRequestNamesTheReferencesRegistryAsService() async throws {
        let tokenQueries = Locked<[String]>([])
        let manifestHosts = Locked<[String]>([])
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/token" {
                tokenQueries.withLock { $0.append(request.url?.query ?? "") }
                return (200, Data(#"{"token":"anon"}"#.utf8), [:])
            }
            if path.hasPrefix("/v2/") {
                manifestHosts.withLock { $0.append(request.url?.host ?? "") }
                return (200, Data(), ["Docker-Content-Digest": Self.digest])
            }
            return (404, Data(), [:])
        }
        let digest = try await makeResolver().resolveDigest("registry.example.com/team/app:1.0")
        XCTAssertEqual(digest, Self.digest)
        XCTAssertEqual(manifestHosts.withLock { $0 }, ["registry.example.com"])
        let query = try XCTUnwrap(tokenQueries.withLock { $0 }.first)
        XCTAssertTrue(query.contains("service=registry.example.com"), query)
        XCTAssertTrue(query.contains("scope=repository:team/app:pull"), query)
    }

    /// Cirrus macOS images are plain OCI image manifests. A registry answers
    /// 404 unless the Accept header names that type, which an index-only
    /// header did not (the live "HTTP 404" for macos-sequoia-base:latest).
    func testManifestAcceptNamesEveryManifestTypeSoPlainOCIImagesResolve() async throws {
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/token" { return (200, Data(#"{"token":"anon"}"#.utf8), [:]) }
            let accept = request.value(forHTTPHeaderField: "Accept") ?? ""
            guard path.hasPrefix("/v2/"), accept.contains("application/vnd.oci.image.manifest.v1+json") else {
                return (404, Data(), [:])
            }
            return (200, Data(), ["Docker-Content-Digest": Self.digest])
        }
        let digest = try await makeResolver().resolveDigest("ghcr.io/cirruslabs/macos-sequoia-base:latest")
        XCTAssertEqual(digest, Self.digest)
        for type in [
            "application/vnd.oci.image.index.v1+json",
            "application/vnd.docker.distribution.manifest.list.v2+json",
            "application/vnd.docker.distribution.manifest.v2+json",
        ] {
            XCTAssertTrue(RegistryDigestResolver.manifestAccept.contains(type), "Accept must also name \(type)")
        }
    }

    func testRegistryErrorsSurfaceWithTheReferenceAndReason() async {
        StubProtocol.handler = { _ in (404, Data(), [:]) }
        do {
            _ = try await makeResolver().resolveDigest("ghcr.io/cirruslabs/missing:latest")
            XCTFail("expected the 404 registry to throw")
        } catch let error as ImageError {
            guard case .malformedVersionFeed(let feed, let reason) = error else {
                return XCTFail("wrong error: \(error)")
            }
            XCTAssertEqual(feed, "ghcr.io/cirruslabs/missing", "the failing reference, not the bare host")
            XCTAssertTrue(reason.contains("404"), reason)
        } catch {
            XCTFail("wrong error type: \(error)")
        }
    }

    /// Docker Hub mints an anonymous token even for a repository that does not exist, then answers the manifest HEAD
    /// with 401. That is "no public image by this name", not an unusable answer (a locally built image is one).
    func testA401OrA403OnTheManifestMeansNoPublicImage() async {
        for status in [401, 403] {
            StubProtocol.handler = { request in
                if request.url?.path == "/token" { return (200, Data(#"{"token":"anon"}"#.utf8), [:]) }
                return (status, Data(), [:])
            }
            do {
                _ = try await makeResolver().resolveDigest("custom-ubuntu-libatomic:latest")
                XCTFail("expected HTTP \(status) to throw")
            } catch let error as ImageError {
                guard case .notOnRegistry(let reference, let host) = error else {
                    return XCTFail("HTTP \(status): wrong error \(error)")
                }
                XCTAssertEqual(reference, "registry-1.docker.io/library/custom-ubuntu-libatomic:latest")
                XCTAssertEqual(host, "registry-1.docker.io")
                XCTAssertTrue(error.localizedDescription.contains("not a public image"), error.localizedDescription)
            } catch {
                XCTFail("wrong error type: \(error)")
            }
        }
    }

    func testAMissingDigestHeaderIsAnErrorNotAGuess() async throws {
        // Token minting succeeds; the manifest HEAD answers without the header.
        StubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/token" { return (200, Data(#"{"token":"anon"}"#.utf8), [:]) }
            if path.hasPrefix("/v2/") { return (200, Data(), [:]) }
            return (404, Data(), [:])
        }
        do {
            _ = try await makeResolver().resolveDigest("ghcr.io/cirruslabs/ubuntu:latest")
            XCTFail("a registry that withholds the digest header must not resolve")
        } catch let error as ImageError {
            guard case .malformedVersionFeed(_, let reason) = error else { return XCTFail("wrong error: \(error)") }
            XCTAssertTrue(reason.contains("Docker-Content-Digest"), reason)
        }
    }

    // MARK: - Reference parsing

    func testReferenceParsing() throws {
        let tagged = try RegistryDigestResolver.parse("ghcr.io/cirruslabs/ubuntu:24.04")
        XCTAssertEqual(tagged.host, "ghcr.io")
        XCTAssertEqual(tagged.repository, "cirruslabs/ubuntu")
        XCTAssertEqual(tagged.tag, "24.04")

        let untagged = try RegistryDigestResolver.parse("ghcr.io/cirruslabs/ubuntu")
        XCTAssertEqual(untagged.tag, "latest", "an untagged reference resolves latest, like docker")
    }

    func testParsingRejectsUnusableReferences() {
        // Digest-pinned references have nothing to resolve, and an empty one names nothing.
        for bad in ["ghcr.io/cirruslabs/ubuntu:latest@sha256:\(String(repeating: "0", count: 64))", ""] {
            XCTAssertThrowsError(try RegistryDigestResolver.parse(bad)) { error in
                guard case ImageError.malformedVersionFeed(_, let reason) = error else {
                    return XCTFail("wrong error: \(error)")
                }
                XCTAssertFalse(reason.isEmpty)
            }
        }
    }

    // MARK: - Docker Hub

    /// `ubuntu:24.04` is `library/ubuntu` on Docker Hub, which mints its token at auth.docker.io and serves
    /// `/v2/` from registry-1.docker.io.
    func testAShortNameResolvesAgainstDockerHub() async throws {
        let tokenRequests = Locked<[URL]>([])
        let manifestRequests = Locked<[URL]>([])
        StubProtocol.handler = { request in
            guard let url = request.url else { return (404, Data(), [:]) }
            if url.path == "/token" {
                tokenRequests.withLock { $0.append(url) }
                return (200, Data(#"{"token":"anon"}"#.utf8), [:])
            }
            if url.path.hasPrefix("/v2/") {
                manifestRequests.withLock { $0.append(url) }
                return (200, Data(), ["Docker-Content-Digest": Self.digest])
            }
            return (404, Data(), [:])
        }

        let digest = try await makeResolver().resolveDigest("ubuntu:24.04")

        XCTAssertEqual(digest, Self.digest)
        let token = try XCTUnwrap(tokenRequests.withLock { $0 }.first)
        XCTAssertEqual(token.host, "auth.docker.io")
        let query = token.query ?? ""
        XCTAssertTrue(query.contains("service=registry.docker.io"), query)
        XCTAssertTrue(query.contains("scope=repository:library/ubuntu:pull"), query)
        let manifest = try XCTUnwrap(manifestRequests.withLock { $0 }.first)
        XCTAssertEqual(manifest.host, "registry-1.docker.io")
        XCTAssertEqual(manifest.path, "/v2/library/ubuntu/manifests/24.04")
    }

    func testDockerHubReferenceParsing() throws {
        let plain = try RegistryDigestResolver.parse("ubuntu")
        XCTAssertEqual(plain.repository, "library/ubuntu")
        XCTAssertEqual(plain.tag, "latest")
        XCTAssertEqual(plain.host, "registry-1.docker.io")

        let namespaced = try RegistryDigestResolver.parse("acme/app:2")
        XCTAssertEqual(namespaced.repository, "acme/app", "a namespace is not a registry host")
        XCTAssertEqual(namespaced.host, "registry-1.docker.io")

        let explicit = try RegistryDigestResolver.parse("docker.io/library/debian:13")
        XCTAssertEqual(explicit.repository, "library/debian")
        XCTAssertEqual(explicit.host, "registry-1.docker.io")
        XCTAssertEqual(explicit.service, "registry.docker.io")

        let other = try RegistryDigestResolver.parse("ghcr.io/cirruslabs/ubuntu:24.04")
        XCTAssertEqual(other.host, "ghcr.io")
        XCTAssertEqual(other.service, "ghcr.io", "a registry that is not Docker Hub is its own token service")
    }
}
