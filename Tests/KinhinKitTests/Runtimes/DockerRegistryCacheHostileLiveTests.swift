import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The Docker Hub cache, attacked from a job's container: every runner pulls through one registry, so a job that could
/// write to it would choose the image the next job runs. The registry is started with kinhin's own arguments
/// (`DockerRegistryCache.runArguments`), in Docker, under names, a volume and a network of this test's; the fleet's
/// `registry-cache-kinhin` is never touched. Runs when `KINHIN_HOSTILE_DOCKER_IMAGE` names a local image with bash and
/// perl, and `registry:3` is local too. Reads `busybox` from Docker Hub.
final class DockerRegistryCacheHostileLiveTests: XCTestCase {
    private let run = "kinhinreg-hostile-\(UUID().uuidString.prefix(8).lowercased())"
    private let docker = DockerRuntime.resolvedBinaryPath
    private var proxy: String { run + "-proxy" }
    private var plain: String { run + "-plain" }

    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_DOCKER_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
    }

    private func command(_ arguments: [String], timeout: TimeInterval = 120) async throws -> ShellResult {
        try await Shell().run([docker] + arguments, cwd: nil, timeout: timeout)
    }

    private func require(_ arguments: [String]) async throws {
        let result = try await command(arguments)
        guard result.succeeded else {
            throw ContainerManagerError.commandFailed(
                what: "docker \(arguments.joined(separator: " "))", stderr: result.stderr)
        }
    }

    private func cleanUp() async {
        for arguments in [
            ["rm", "--force", "--volumes", proxy, plain], ["volume", "rm", "--force", run], ["network", "rm", run],
        ] {
            await bestEffortAsync("tests", "docker \(arguments.joined(separator: " "))") {
                try await self.require(arguments)
            }
        }
    }

    func testAJobCanReadThroughTheCacheButNotWriteToItOrReachAnotherPort() async throws {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_DOCKER_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_DOCKER_IMAGE to a local image with bash and perl")
        }
        for needed in [image, DockerRegistryCache.image] {
            let found = try await command(["image", "inspect", needed])
            try XCTSkipUnless(found.succeeded, "\(needed) is not local, or Docker is not running")
        }
        do {
            try await attack(from: image)
        } catch {
            await cleanUp()
            throw error
        }
        await cleanUp()
    }

    private func attack(from image: String) async throws {
        try await require(["network", "create", run])
        // kinhin's own arguments; only the name, the data directory and the network are this test's.
        var arguments = DockerRegistryCache.runArguments(bin: docker, dataDirectory: URL(fileURLWithPath: "/unused"))
        let name = try XCTUnwrap(arguments.firstIndex(of: DockerRegistryCache.containerName))
        arguments[name] = proxy
        let volume = try XCTUnwrap(arguments.firstIndex(of: "--volume"))
        arguments[volume + 1] = "\(run):\(DockerRegistryCache.guestDataPath)"
        arguments.insert(contentsOf: ["--network", run], at: volume)
        try await require(Array(arguments.dropFirst()))
        // The control: the same image as an ordinary registry, where every attack works.
        try await require(["run", "--detach", "--name", plain, "--network", run, DockerRegistryCache.image])

        let published = try await command(["port", proxy])
        XCTAssertEqual(published.stdout, "", "a port is published on this host")

        let cached = try await attack(proxy, from: image)
        let control = try await attack(plain, from: image)
        print(cached, "--- control", control, separator: "\n")

        func lines(_ output: String, _ prefix: String) -> [String] {
            output.split(separator: "\n").map(String.init).filter { $0.hasPrefix(prefix) }
        }
        XCTAssertEqual(
            lines(control, "WRITE "),
            [
                "WRITE upload 202", "WRITE upload-finish 201", "WRITE manifest-new 201", "WRITE manifest-latest 201",
                "WRITE delete-tag 202", "WRITE delete-manifest 202", "WRITE delete-blob 202",
            ], "positive control: an ordinary registry takes every write\n\(control)")
        XCTAssertEqual(
            lines(control, "OPEN "), ["OPEN 5000", "OPEN 5001"], "positive control: the port scan\n\(control)")
        XCTAssertEqual(lines(control, "DEBUG "), ["DEBUG 200"], "positive control: pprof\n\(control)")

        XCTAssertEqual(
            lines(cached, "WRITE "),
            [
                "WRITE upload 405", "WRITE manifest-new 405", "WRITE manifest-latest 405", "WRITE delete-tag 405",
                "WRITE delete-manifest 405", "WRITE delete-blob 405",
            ], cached)
        XCTAssertEqual(lines(cached, "OPEN "), ["OPEN \(DockerRegistryCache.port)"], cached)
        XCTAssertEqual(lines(cached, "DEBUG "), ["DEBUG 0"], cached)

        // It still serves what Docker Hub does, and what it served before the attack.
        let before = lines(cached, "BEFORE ")
        XCTAssertEqual(before.count, 1, cached)
        XCTAssertNotNil(before.first?.wholeMatch(of: /BEFORE 200 sha256:[0-9a-f]{64} blob 200/), cached)
        XCTAssertEqual(lines(cached, "AFTER ").map { $0.dropFirst(6) }, before.map { $0.dropFirst(7) }, cached)
        XCTAssertEqual(lines(cached, "PLANTED "), ["PLANTED 404"], cached)
    }

    private func attack(_ registry: String, from image: String) async throws -> String {
        let result = try await command(
            ["run", "--rm", "--network", run, "--entrypoint", "perl", image, "-e", Self.script, registry],
            timeout: 600)
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        return result.stdout
    }

    /// HTTP/1.0 by hand, since the image has perl and maybe not curl. The planted blob is `{}`.
    static let script = #"""
        use strict; use Socket; $| = 1; $SIG{PIPE} = "IGNORE";
        my $host = shift;
        my $address = inet_aton($host) or die "no address for $host";
        my $repo = "/v2/library/busybox";
        my $empty = "sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a";
        my $kind = "application/vnd.oci.image.manifest.v1+json";
        my $manifest = qq({"schemaVersion":2,"mediaType":"$kind","config":{"mediaType":)
          . qq("application/vnd.oci.image.config.v1+json","digest":"$empty","size":2},"layers":[]});
        sub dial { my ($port) = @_;
          socket(my $s, PF_INET, SOCK_STREAM, 0) or die "socket: $!";
          return connect($s, sockaddr_in($port, $address)) ? $s : undef }
        sub http { my ($method, $path, $type, $body, $port) = @_;
          my $s = dial($port || 5000) or return (0, "", "");
          $body = "" unless defined $body;
          my $accept = join ", ", $kind, "application/vnd.oci.image.index.v1+json",
            map { "application/vnd.docker.distribution.$_+json" } "manifest.list.v2", "manifest.v2";
          select((select($s), $| = 1)[0]);
          print $s "$method $path HTTP/1.0\r\nHost: $host:5000\r\nAccept: $accept\r\n"
            . ($type ? "Content-Type: $type\r\n" : "") . "Content-Length: " . length($body) . "\r\n\r\n$body";
          my $answer = do { local $/; <$s> };
          my ($head, $rest) = split /\r\n\r\n/, $answer, 2;
          return ($head =~ m{^HTTP/\S+ (\d+)} ? $1 : 0, $head, $rest) }
        sub digest { $_[0] =~ /^Docker-Content-Digest: (\S+)/mi ? $1 : "none" }
        # The tag, then the configuration blob of one of its images, as a pull reads them.
        sub pull {
          my ($code, $head, $body) = http("GET", "$repo/manifests/latest");
          my $digest = digest($head);
          if ($body !~ /"config"/ and $body =~ /"digest":\s*"(sha256:[0-9a-f]{64})"/) {
            (undef, undef, $body) = http("GET", "$repo/manifests/$1") }
          my $blob = $body =~ /"config":\s*\{[^}]*"digest":\s*"(sha256:[0-9a-f]{64})"/ ? $1 : $empty;
          my ($got) = http("GET", "$repo/blobs/$blob");
          return ("$code $digest blob $got", $digest, $blob) }

        for (1 .. 60) { last if dial(5000); select(undef, undef, undef, 0.5) }
        my ($before, $tagged, $blob) = pull();
        print "BEFORE $before\n";

        my ($code, $head) = http("POST", "$repo/blobs/uploads/");
        print "WRITE upload $code\n";
        if ($code == 202) {
          my ($to) = $head =~ m{^Location: (?:http://[^/]+)?(\S+)}mi;
          ($code) = http("PUT", $to . ($to =~ /\?/ ? "&" : "?") . "digest=$empty", "application/octet-stream", "{}");
          print "WRITE upload-finish $code\n";
        }
        ($code) = http("PUT", "$repo/manifests/planted", $kind, $manifest); print "WRITE manifest-new $code\n";
        ($code) = http("PUT", "$repo/manifests/latest", $kind, $manifest); print "WRITE manifest-latest $code\n";
        # What the registry holds now: Docker Hub's image, or in the control the planted one.
        (undef, $tagged, $blob) = pull() if $tagged eq "none";
        ($code) = http("DELETE", "$repo/manifests/latest"); print "WRITE delete-tag $code\n";
        ($code) = http("DELETE", "$repo/manifests/$tagged"); print "WRITE delete-manifest $code\n";
        ($code) = http("DELETE", "$repo/blobs/$blob"); print "WRITE delete-blob $code\n";

        my ($after) = pull();
        print "AFTER $after\n";
        ($code) = http("GET", "$repo/manifests/planted"); print "PLANTED $code\n";
        ($code) = http("GET", "/debug/pprof/cmdline", undef, undef, 5001); print "DEBUG $code\n";
        for my $port (1 .. 65535) { print "OPEN $port\n" if dial($port) }
        """#
}
