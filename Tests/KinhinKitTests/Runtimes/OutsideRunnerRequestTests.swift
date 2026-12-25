import Foundation
import XCTest

@testable import KinhinKit

final class OutsideRunnerRequestTests: XCTestCase {
    private func tart(_ arguments: String...) throws -> OutsideRunnerRequest {
        try OutsideRunnerRequest.parse(tool: "tart", arguments: arguments)
    }

    private func assertRefused(_ tool: String, _ arguments: [String], line: UInt = #line) {
        XCTAssertThrowsError(try OutsideRunnerRequest.parse(tool: tool, arguments: arguments), line: line) {
            XCTAssertTrue($0 is OutsideRunnerRequest.Refused, "\($0)", line: line)
        }
    }

    /// The calls in Atlassian's 6.0.8 scripts, as written there.
    func testTheCallsOfAtlassiansScripts() throws {
        XCTAssertEqual(try tart("list", "--source", "local", "-q"), .list)
        XCTAssertEqual(try tart("pull", "ghcr.io/atlassian/bitbucket-pipelines-tart-clone:1"), .pull)
        XCTAssertEqual(try tart("clone", "ghcr.io/a/b:1", "uuid_1-clone"), .clone(name: "uuid_1-clone"))
        XCTAssertEqual(try tart("set", "vm", "--cpu", "12", "--memory", "32768"), .set(name: "vm"))
        XCTAssertEqual(
            try tart(
                "run", "vm", "--no-audio", "--no-graphics", "--dir=tmp:/w/u/tmp", #"--dir=/Volumes/My\ S/build:/w"#),
            .run(name: "vm", shares: [.init(name: "tmp", path: "/w/u/tmp"), .init(name: "build", path: "/w")]))
        XCTAssertEqual(try tart("ip", "vm", "--wait", "30000"), .ip(name: "vm"))
        XCTAssertEqual(try tart("stop", "vm"), .stop(name: "vm"))
        XCTAssertEqual(try tart("delete", "a", "b"), .delete(names: ["a", "b"]))
        XCTAssertEqual(
            try OutsideRunnerRequest.parse(
                tool: "sshpass", arguments: ["-p", "admin", "ssh", "admin@192.168.64.7", "cd \"/a b\" && x"]),
            .ssh(ip: "192.168.64.7", command: "cd \"/a b\" && x"))
    }

    func testAnythingElseIsRefused() {
        let run = ["run", "vm", "--no-audio", "--no-graphics"]
        for arguments in [
            [], ["list"], ["list", "--source", "oci", "-q"], ["exec", "vm", "sh"], ["export", "vm"],
            ["push", "a", "b"],
            ["pull"], ["pull", "--insecure"], ["clone", "a"], ["clone", "a", "-x"], ["clone", "a", "b/c"],
            ["clone", "a", "b\n"], ["set", "vm", "--disk-size", "9"], ["set", "vm", "--cpu", "-1", "--memory", "1"],
            ["run", "vm"], run + ["--net-bridged=en0"], run + ["--disk=/etc/passwd"], run + ["--dir=/Users"],
            run + ["--dir=home:/Users"], run + ["--dir=tmp:/w:tag=x"], run + ["--dir=tmp:/a", "--dir=tmp:/b"],
            ["ip", "vm"], ["ip", "vm", "--resolver", "arp"], ["delete"], ["delete", "a", "--x"],
            ["list", "--source", "local", "-q", "x\0"], ["pull", String(repeating: "a", count: 300_000)],
        ] { assertRefused("tart", arguments) }
        for arguments in [
            ["-p", "admin", "ssh", "root@1.2.3.4", "x"], ["-p", "admin", "ssh", "admin@-oProxyCommand=x", "x"],
            ["-p", "admin", "ssh", "admin@host", "x"], ["-p", "admin", "scp", "admin@1.2.3.4", "x"],
            ["-e", "admin", "ssh", "admin@1.2.3.4", "x"], ["-p", "admin", "ssh", "admin@1.2.3.4", "x", "y"],
        ] { assertRefused("sshpass", arguments) }
        assertRefused("sh", ["-c", "true"])
    }

    func testCredential() throws {
        let credential = try OutsideRunnerCredential(bundle: OutsideRunnerScratch.bundle)
        XCTAssertEqual(credential.folder, OutsideRunnerScratch.uuid)
        XCTAssertEqual(credential.secret, OutsideRunnerScratch.secret)
        let parts = OutsideRunnerScratch.bundle.split(separator: "|").map(String.init)
        XCTAssertEqual(
            try OutsideRunnerCredential(bundle: "\(parts[0])||\(OutsideRunnerScratch.uuid)|c|s").runner, parts[2])
        for bad in [
            "", "a|b|c|d|e", "\(parts[0])||{../../x}|c|s", "\(parts[0])||\(parts[2])|c|s\n-Dx",
            "\(parts[0])||\(parts[2])|c|",
        ] {
            XCTAssertThrowsError(try OutsideRunnerCredential(bundle: bad), bad)
        }
    }

    func testTheSecretIsInNoArgumentAndNoEnvironment() throws {
        let scratch = try OutsideRunnerScratch()
        defer { scratch.remove() }
        // Files every host has, for the Linux line built on a Mac too.
        let tools = OutsideRunnerBubblewrap.Tools(bubblewrap: "/usr/bin/bwrap", socat: "/bin/cat", cli: "/bin/echo")
        for host in [HostOS.macOS, .linux] {
            let program = OutsideRunnerProgram(
                layout: scratch.layout, program: scratch.program,
                credential: try OutsideRunnerCredential(bundle: OutsideRunnerScratch.bundle), relayPort: 61_443,
                host: host, bubblewrap: tools)
            XCTAssertTrue(program.secretArgument.contains(OutsideRunnerScratch.secret))
            let arguments = try program.arguments
            let visible = arguments + program.environment.map { "\($0)=\($1)" }
            XCTAssertFalse(visible.contains { $0.contains(OutsideRunnerScratch.secret) }, "\(host)")
            XCTAssertTrue(arguments.contains("-Dbitbucket.pipelines.runner.runtime=macos-tart"))
            XCTAssertTrue(arguments.contains("@\(scratch.layout.link.path)/control/arguments"))
            // Every connection goes through the relay; as properties, which the runner does not pass on to a step.
            for scheme in ["http", "https"] {
                XCTAssertTrue(arguments.contains("-D\(scheme).proxyHost=127.0.0.1"))
                XCTAssertTrue(arguments.contains("-D\(scheme).proxyPort=61443"))
            }
            XCTAssertFalse(program.environment.keys.contains { $0.lowercased().hasSuffix("_proxy") })
            let jar = try XCTUnwrap(arguments.firstIndex(of: "-jar"))
            XCTAssertLessThan(try XCTUnwrap(arguments.firstIndex(of: "-Dhttps.proxyPort=61443")), jar)
        }
        // Atlassian's runner splits its commands at spaces.
        XCTAssertFalse(scratch.layout.linkedWork.path.contains(" "))
        XCTAssertTrue(scratch.layout.work.path.contains(" "))
    }

    /// On a Mac, the line that passed the live runs; on Linux, bubblewrap, and nothing without it.
    func testTheLauncherByHost() throws {
        let scratch = try OutsideRunnerScratch()
        defer { scratch.remove() }
        let credential = try OutsideRunnerCredential(bundle: OutsideRunnerScratch.bundle)
        let mac = OutsideRunnerProgram(
            layout: scratch.layout, program: scratch.program, credential: credential, relayPort: 61_443, host: .macOS)
        XCTAssertEqual(try mac.launcher, "/usr/bin/sandbox-exec")
        XCTAssertEqual(
            Array(try mac.arguments.prefix(4)),
            [
                "-f", scratch.layout.profile.path, scratch.program.path + "/jdk/Contents/Home/bin/java",
                "@\(scratch.layout.link.path)/control/arguments",
            ])
        XCTAssertEqual(try mac.arguments.dropFirst(3).map { $0 }, mac.javaArguments)
        XCTAssertEqual(mac.environment["PATH"], "\(scratch.layout.link.path)/shims:/usr/bin:/bin:/usr/sbin:/sbin")
        XCTAssertEqual(mac.environment["LANG"], "en_US.UTF-8")

        var linux = OutsideRunnerProgram(
            layout: scratch.layout, program: scratch.program, credential: credential, relayPort: 61_443, host: .linux)
        XCTAssertThrowsError(try linux.arguments)
        XCTAssertThrowsError(try linux.launcher)
        linux.bubblewrap = .init(bubblewrap: "/usr/bin/bwrap", socat: "/bin/cat", cli: "/bin/echo")
        XCTAssertEqual(try linux.launcher, "/usr/bin/bwrap")
        XCTAssertEqual(linux.environment, [:], "bubblewrap sets the runner's environment")
        let arguments = try linux.arguments
        XCTAssertEqual(Array(arguments.suffix(linux.javaArguments.count)), linux.javaArguments)
        XCTAssertTrue(arguments.contains(scratch.program.path + "/jdk"), "the JDK of Temurin's Linux archive")
        XCTAssertEqual(
            OutsideRunnerProgram.javaHome(program: scratch.program, host: .macOS).path,
            scratch.program.appendingPathComponent("jdk/Contents/Home").path)
    }

    func testFrames() throws {
        var fds: [Int32] = [0, 0]
        XCTAssertEqual(socketpair(AF_UNIX, streamSocketType, 0, &fds), 0)
        defer { fds.forEach { _ = systemClose($0) } }
        let bytes = Data([0, 255, 10, 13, 0xC3])
        for frame in OutsideRunnerFrame.output(bytes, to: .stderr) + [.exit(7)] {
            XCTAssertTrue(frame.send(to: fds[0]))
        }
        XCTAssertEqual(OutsideRunnerFrame.receive(from: fds[1]), .init(kind: .stderr, payload: bytes))
        XCTAssertEqual(OutsideRunnerFrame.receive(from: fds[1]), .exit(7))
        // A length over the limit is not believed.
        XCTAssertTrue(OutsideRunnerFrame.writeAll(Data([1, 255, 255, 255, 255]), to: fds[0]))
        XCTAssertNil(OutsideRunnerFrame.receive(from: fds[1]))
        let big = OutsideRunnerFrame.output(Data(count: OutsideRunnerFrame.maximumPayload + 5), to: .stdout)
        XCTAssertEqual(big.map(\.payload.count), [OutsideRunnerFrame.maximumPayload, 5])
    }
}
