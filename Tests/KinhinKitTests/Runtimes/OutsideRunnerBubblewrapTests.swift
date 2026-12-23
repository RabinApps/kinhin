import Foundation
import XCTest

@testable import KinhinKit

/// The bubblewrap line of an outside runner on a Linux host, built over a made-up host: what it mounts, in which order,
/// and the Landlock rules it hands `__outside-runner-exec`. `OutsideRunnerBubblewrapLiveTests` runs it.
final class OutsideRunnerBubblewrapTests: XCTestCase {
    private var scratch: OutsideRunnerScratch!
    private static let relayPort: UInt16 = 61_443
    private static let tools = OutsideRunnerBubblewrap.Tools(
        bubblewrap: "/usr/bin/bwrap", socat: "/usr/bin/socat", cli: "/opt/kinhin/kinhin")
    private static let loader = "/lib/ld-linux-aarch64.so.1"

    /// A merged-`/usr` host like Ubuntu's, without `ps`.
    private static let host = OutsideRunnerBubblewrap.FileSystem(
        entry: { path in
            switch path {
            case "/usr/lib", "/usr/share/zoneinfo", "/etc/ssl/certs": return .directory
            case "/lib": return .link("usr/lib")
            case "/etc/ld.so.cache": return .file
            case "/etc/localtime": return .link("/usr/share/zoneinfo/Europe/Zurich")
            default: return .missing
            }
        },
        realFile: { path in
            let name = (path as NSString).lastPathComponent
            switch name {
            case "ps": return nil
            case "sh": return "/usr/bin/dash"
            default: return path.hasPrefix("/bin/") || path.hasPrefix("/usr/bin/") ? "/usr/bin/\(name)" : nil
            }
        },
        interpreter: { _ in loader })

    override func setUpWithError() throws {
        scratch = try OutsideRunnerScratch()
    }

    override func tearDown() {
        scratch?.remove()
    }

    private func sandbox(program: URL? = nil) throws -> OutsideRunnerBubblewrap {
        var sandbox = OutsideRunnerBubblewrap(
            layout: scratch.layout, program: program ?? scratch.program, runnerFolder: OutsideRunnerScratch.uuid,
            relayPort: Self.relayPort, tools: Self.tools)
        sandbox.fileSystem = Self.host
        return sandbox
    }

    /// The pairs that follow `flag`, in order.
    private func pairs(_ arguments: [String], _ flag: String) -> [(String, String)] {
        arguments.indices.filter { arguments[$0] == flag && $0 + 2 < arguments.count }
            .map { (arguments[$0 + 1], arguments[$0 + 2]) }
    }

    /// The bubblewrap options, before the command it runs.
    private func options(_ arguments: [String]) throws -> [String] {
        Array(arguments.prefix(upTo: try XCTUnwrap(arguments.firstIndex(of: "--"))))
    }

    private func confinement(_ arguments: [String]) throws -> (rules: OutsideRunnerLandlock, command: [String]) {
        let start = try XCTUnwrap(arguments.firstIndex(of: "--"))
        XCTAssertEqual(
            Array(arguments[(start + 1)...(start + 2)]), [Self.tools.cli, OutsideRunnerExecCommand.command])
        return try OutsideRunnerLandlock.parse(Array(arguments[(start + 3)...]))
    }

    func testNamespacesAndNoOtherWayOut() throws {
        let options = try options(try sandbox().runnerArguments(java: ["-version"]))
        for flag in [
            "--unshare-user", "--unshare-pid", "--unshare-net", "--unshare-ipc", "--unshare-uts",
            "--unshare-cgroup-try",
            "--die-with-parent", "--new-session", "--clearenv",
        ] {
            XCTAssertTrue(options.contains(flag), flag)
        }
        XCTAssertFalse(options.contains("--share-net"))
        XCTAssertEqual(pairs(options, "--cap-drop").first?.0, "ALL")
        // The root is a tmpfs, mounted read-only once everything is in it.
        let root = try XCTUnwrap(options.firstIndex(of: "--tmpfs"))
        XCTAssertEqual(options[root + 1], "/")
        let last = try XCTUnwrap(options.lastIndex(of: "--remount-ro"))
        XCTAssertEqual(Array(options[last...]), ["--remount-ro", "/", "--chdir", scratch.layout.home.path])
    }

    func testNothingOfTheUsersOrTheHostsButWhatJavaNeeds() throws {
        let options = try options(try sandbox().runnerArguments(java: ["-version"]))
        let binds = pairs(options, "--ro-bind") + pairs(options, "--bind")
        let home = NSHomeDirectory()
        let tops = [scratch.top.path, try XCTUnwrap(OutsideRunnerLayout.resolved(scratch.top)).path]
        let system = ["/usr/lib", "/etc/ld.so.cache", "/usr/share/zoneinfo", "/etc/ssl/certs", "/usr/bin/"]
        for (source, destination) in binds {
            // Nothing that holds a home folder, and nothing but the runner's own files, the system's and the CLI.
            XCTAssertFalse(home.hasPrefix(source + "/") || source == home || source == "/home", source)
            XCTAssertFalse(destination == "/home" || destination == "/root", destination)
            XCTAssertTrue(
                tops.contains { source.hasPrefix($0 + "/") } || source == Self.tools.cli
                    || system.contains { source == $0 || ($0.hasSuffix("/") && source.hasPrefix($0)) }, source)
        }
        // The host's own /etc gives only these; the rest is written for the sandbox.
        let etc = binds.filter { $0.1.hasPrefix("/etc/") }
        XCTAssertEqual(
            Set(etc.filter { $0.0.hasPrefix("/etc/") }.map(\.1)), ["/etc/ld.so.cache", "/etc/ssl/certs"])
        for name in OutsideRunnerBubblewrap.etcFiles {
            XCTAssertTrue(
                etc.contains { $0 == (scratch.layout.sandboxEtc.appendingPathComponent(name).path, "/etc/\(name)") },
                name)
        }
        XCTAssertTrue(pairs(options, "--symlink").contains { $0 == ("usr/lib", "/lib") })
        XCTAssertTrue(
            pairs(options, "--symlink").contains { $0 == ("/usr/share/zoneinfo/Europe/Zurich", "/etc/localtime") })
        XCTAssertTrue(
            pairs(options, "--symlink").contains { $0 == (scratch.layout.root.path, scratch.layout.link.path) })
        // Read-only: the program, the shims, the empty home, the CLI and the control folder.
        let readOnly = pairs(options, "--ro-bind").map(\.0)
        for path in [
            scratch.program.path, scratch.layout.shims.path, scratch.layout.home.path, scratch.layout.logback.path,
            Self.tools.cli, scratch.layout.control.path,
        ] {
            XCTAssertTrue(readOnly.contains(path), path)
        }
        // Writable: `work` and `tmp`, and folders below `work`.
        let work = scratch.layout.work.path
        for source in pairs(options, "--bind").map(\.0) {
            XCTAssertTrue(
                [work, scratch.layout.temporary.path].contains(source) || source.hasPrefix(work + "/"), source)
        }
    }

    /// `work`, the runner's folder and each share onto itself, in that order, so none can be renamed or replaced.
    func testTheSharesAreBoundOntoThemselvesAfterWork() throws {
        let options = try options(try sandbox().runnerArguments(java: ["-version"]))
        let runner = scratch.layout.work.appendingPathComponent(OutsideRunnerScratch.uuid).path
        let expected =
            [scratch.layout.work.path, runner]
            + OutsideRunnerRequest.shareNames.sorted().map { "\(runner)/\($0)" } + [scratch.layout.temporary.path]
        let writable = pairs(options, "--bind")
        XCTAssertEqual(writable.map(\.0), expected)
        XCTAssertEqual(writable.map(\.1), expected)
        // After the read-only binds, so nothing hides them.
        let lastReadOnly = try XCTUnwrap(options.lastIndex(of: "--ro-bind"))
        XCTAssertGreaterThan(try XCTUnwrap(options.firstIndex(of: "--bind")), lastReadOnly)
    }

    func testOnlyTheAllowedCommandsAreThere() throws {
        let options = try options(try sandbox().runnerArguments(java: ["-version"]))
        let tmpfs = pairs(options, "--tmpfs").map(\.0)
        XCTAssertTrue(options.contains("/usr/bin") && options.contains("/bin"))
        XCTAssertEqual(options.filter { $0 == "--tmpfs" }.count, 3, "\(tmpfs)")
        let commands = pairs(options, "--ro-bind").filter { $0.1.hasPrefix("/bin/") || $0.1.hasPrefix("/usr/bin/") }
        let allowed = Set(OutsideRunnerBubblewrap.commands + [OutsideRunnerBubblewrap.socat])
        XCTAssertTrue(Set(commands.map(\.1)).isSubset(of: allowed))
        XCTAssertFalse(commands.contains { $0.1 == "/bin/ps" }, "this host has no ps")
        XCTAssertTrue(commands.contains { $0 == ("/usr/bin/dash", "/bin/sh") }, "each as the file it is")
        XCTAssertTrue(commands.contains { $0 == ("/usr/bin/socat", "/usr/bin/socat") })
        for name in ["sw_vers", "sysctl", "perl", "python3", "curl", "ln", "mv", "cp"] {
            XCTAssertFalse(commands.contains { $0.1.hasSuffix("/\(name)") }, name)
        }
    }

    func testLandlockRunsOnlyWhatIsAllowedAndReadsNoProc() throws {
        let sandbox = try sandbox()
        let (rules, command) = try confinement(try sandbox.runnerArguments(java: ["-version"]))
        let javaHome = scratch.program.path + "/jdk"
        XCTAssertTrue(rules.execute.contains(javaHome))
        XCTAssertTrue(rules.execute.contains(scratch.layout.shims.path))
        XCTAssertTrue(rules.execute.contains(Self.loader), "the kernel opens the loader to run it")
        XCTAssertTrue(rules.execute.contains("/usr/bin/socat"))
        XCTAssertTrue(
            Set(rules.execute).isSubset(
                of: Set(
                    OutsideRunnerBubblewrap.commands + [
                        "/usr/bin/socat", Self.loader, javaHome, scratch.layout.shims.path,
                    ])))
        XCTAssertEqual(rules.write, [scratch.layout.work.path, scratch.layout.temporary.path, "/dev/null"])
        XCTAssertFalse(rules.read.contains { $0 == "/" || $0.hasPrefix("/proc") || $0.hasPrefix("/sys") })
        XCTAssertFalse(rules.read.contains(scratch.layout.root.path))
        XCTAssertEqual(rules.ports, [Self.relayPort])

        XCTAssertEqual(Array(command.prefix(2)), ["/bin/sh", "-c"])
        XCTAssertEqual(Array(command.suffix(2)), ["sh", "-version"])
        let relay = scratch.layout.link.path + "/control/relay"
        XCTAssertEqual(
            command[2],
            "/usr/bin/socat TCP-LISTEN:61443,bind=127.0.0.1,fork,reuseaddr \(ShellWord.quoted("UNIX-CONNECT:\(relay)"))"
                + " & exec \(ShellWord.quoted(javaHome + "/bin/java")) \"$@\"")
    }

    func testTheSweepRunsWithoutTheRelay() throws {
        let arguments = try sandbox().scriptArguments("rm -rf \"$1\"/*", ["/a b"])
        let (rules, command) = try confinement(arguments)
        XCTAssertEqual(command, ["/bin/bash", "-c", "rm -rf \"$1\"/*", "bash", "/a b"])
        XCTAssertEqual(rules.ports, [])
        XCTAssertFalse(rules.execute.contains("/usr/bin/socat"))
        XCTAssertFalse(pairs(try options(arguments), "--ro-bind").contains { $0.1 == "/usr/bin/socat" })
    }

    func testTheEnvironmentIsTheRunnersAlone() throws {
        let options = try options(try sandbox().runnerArguments(java: []))
        let clear = try XCTUnwrap(options.firstIndex(of: "--clearenv"))
        let set = options.indices.filter { options[$0] == "--setenv" }
        XCTAssertTrue(set.allSatisfy { $0 > clear })
        let environment = Dictionary(uniqueKeysWithValues: set.map { (options[$0 + 1], options[$0 + 2]) })
        let link = scratch.layout.link.path
        XCTAssertEqual(environment["PATH"], "\(link)/shims:/usr/bin:/bin")
        XCTAssertEqual(environment["HOME"], "\(link)/home")
        XCTAssertEqual(Set(environment.keys), ["PATH", "HOME", "TMPDIR", "USER", "LOGNAME", "LANG"])
    }

    func testInfoDescriptor() throws {
        let options = try options(try sandbox().runnerArguments(java: [], infoDescriptor: 5))
        XCTAssertEqual(Array(options.suffix(2)), ["--info-fd", "5"])
        XCTAssertFalse(try self.options(try sandbox().runnerArguments(java: [])).contains("--info-fd"))
    }

    func testAPathWithAControlCharacterIsRefused() throws {
        let bad = scratch.top.appendingPathComponent("pro\ngram", isDirectory: true)
        XCTAssertThrowsError(try sandbox(program: bad).runnerArguments(java: []))
        XCTAssertThrowsError(try sandbox(program: bad).scriptArguments("true", []))
        // Spaces are fine: bubblewrap takes each path as one argument.
        XCTAssertNoThrow(try sandbox(program: scratch.top.appendingPathComponent("a b")).runnerArguments(java: []))
        XCTAssertFalse(OutsideRunnerBubblewrap.isPlainPath("relative"))
    }

    func testAHostWithoutAShellOrSocatIsRefused() throws {
        var sandbox = try sandbox()
        var noShell = Self.host
        noShell.realFile = { $0.hasSuffix("/sh") ? nil : $0 }
        sandbox.fileSystem = noShell
        XCTAssertThrowsError(try sandbox.scriptArguments("true", []))
        var noSocat = Self.host
        noSocat.realFile = { $0.hasSuffix("socat") ? nil : Self.host.realFile($0) }
        sandbox.fileSystem = noSocat
        XCTAssertThrowsError(try sandbox.runnerArguments(java: []))
        XCTAssertNoThrow(try sandbox.scriptArguments("true", []), "the sweep needs no socat")
    }

    func testTheChildsPIDFromBubblewrapsInfo() {
        let info = Data(
            """
            {
                "child-pid": 790,
                "cgroup-namespace": 4026533102,
                "net-namespace": 4026533103
            }
            """.utf8)
        XCTAssertEqual(OutsideRunnerBubblewrap.childPID(info: info), 790)
        for bad in ["", "{}", "{\"child-pid\": -1}", "{\"child-pid\": \"7\"}", "[790]", "{\"child-pid\": 99999999999}"]
        {
            XCTAssertNil(OutsideRunnerBubblewrap.childPID(info: Data(bad.utf8)), bad)
        }
    }

    func testTheEtcFiles() {
        let files = OutsideRunnerBubblewrap.etcContents(user: "ci", uid: 1001, group: "ci", gid: 1001, home: "/r/home")
        XCTAssertEqual(Set(files.keys), Set(OutsideRunnerBubblewrap.etcFiles))
        XCTAssertEqual(files["passwd"], "ci:x:1001:1001::/r/home:/bin/sh\n")
        XCTAssertEqual(files["group"], "ci:x:1001:\n")
        XCTAssertTrue(files["hosts"]?.contains("127.0.0.1\tlocalhost \(OutsideRunnerBubblewrap.hostname)") == true)
        XCTAssertEqual(files["nsswitch.conf"], "passwd: files\ngroup: files\nhosts: files\n")
    }

    /// The Mac's profile still runs the JDK of Temurin's macOS bundle, as the live runs did.
    func testTheSeatbeltProfileKeepsItsJavaRule() throws {
        let profile = try OutsideRunnerSandbox(
            layout: scratch.layout, program: scratch.program, runnerFolder: OutsideRunnerScratch.uuid,
            relayPort: Self.relayPort
        ).profile()
        let java = scratch.program.path + "/jdk/Contents/Home"
        XCTAssertTrue(
            profile.contains("(literal \"\(java)/bin/java\") (literal \"\(java)/lib/jspawnhelper\")"), profile)
    }
}
