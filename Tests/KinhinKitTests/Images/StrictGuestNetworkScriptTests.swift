import XCTest

@testable import KinhinKit

/// `runnerUserNetworkRulesScript` run for real against stand-ins for everything that would touch a guest (`sudo`,
/// `pfctl`, `nft`, `perl`, `pkill`, `id`, `uname`, `ipconfig`, `sleep`). The stand-in `sudo` refuses a command given by
/// absolute path, so no real `pfctl` or `pkill` can run, and `PATH` holds only the stand-ins and the shell's own tools.
/// The stand-in network is a model: a connection between two different users is refused when the rules were loaded and
/// `enforces` is true, which is how a pf that does not behave as the script believes is simulated. Whether real pf
/// behaves that way is `RunnerUsersNetworkHostileLiveTests`, not run here.
final class StrictGuestNetworkScriptTests: XCTestCase {
    private var scratch: URL!
    private var bin: URL { scratch.appendingPathComponent("bin") }
    private var log: URL { scratch.appendingPathComponent("log") }
    private var state: URL { scratch.appendingPathComponent("state") }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kn-sgn-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: log.path, contents: nil)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func stub(_ name: String, _ body: String) throws {
        let url = bin.appendingPathComponent(name)
        try "#!/bin/bash\necho \"\(name) $*\" >> \"\(log.path)\"\n\(body)\n".write(
            to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    private func run(_ script: String) throws -> (status: Int32, stderr: String, log: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", script]
        process.environment = ["PATH": bin.path + ":/usr/bin:/bin"]
        let err = Pipe()
        process.standardError = err
        try process.runWithClearSignalMask()
        let stderr = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitForExit()
        let lines = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        return (process.terminationStatus, stderr, lines)
    }

    /// `sudo -n [-u user] cmd...` runs `cmd` through `PATH` as itself, remembering the user in `KINHIN_STUB_USER`.
    private func stubSudo() throws {
        try stub(
            "sudo",
            """
            args=("$@")
            i=0
            [ "${args[$i]}" = -n ] && i=$((i + 1))
            if [ "${args[$i]}" = -u ]; then export KINHIN_STUB_USER="${args[$((i + 1))]}"; i=$((i + 2)); fi
            case "${args[$i]}" in /*) echo "stand-in sudo: refusing ${args[$i]}" >&2; exit 97 ;; esac
            exec "${args[@]:$i}"
            """)
    }

    /// A macOS guest with runner users 1...`users`. `loads`: whether `pfctl` accepts the rules. `enforces`: whether
    /// loaded rules separate two users. `ownWorks`: whether a user still reaches its own listener.
    private func macGuest(
        users: Int = 2, loads: Bool = true, enforces: Bool = true, ownWorks: Bool = true,
        address: String = "192.168.64.5"
    ) throws {
        try stubSudo()
        try stub("uname", "echo Darwin")
        try stub("sleep", "true")
        try stub("pkill", "true")
        try stub("nft", "exit 99")
        try stub("ipconfig", address.isEmpty ? "exit 1" : "echo \(address)")
        try stub(
            "id",
            """
            n="${2#kinhin-r}"
            case "$2" in kinhin-r[1-9]) [ "$n" -le \(users) ] && echo $((600 + n)) && exit 0 ;; esac
            exit 1
            """)
        try stub(
            "pfctl",
            """
            case "$*" in
              "-f /etc/pf.conf"|"-E") exit 0 ;;
              "-a \(RunnerBootstrap.runnerNetworkAnchor) -f -")
                \(loads ? "cat > \"\(state.path)/rules\"; exit 0" : "cat >/dev/null; exit 1") ;;
              "-a \(RunnerBootstrap.runnerNetworkAnchor) -sr") cat "\(state.path)/rules" 2>/dev/null; exit 0 ;;
            esac
            exit 64
            """)
        // Listener: remember who owns the port. Client: the model of the network.
        try stub(
            "perl",
            """
            if [ "$#" -ge 5 ] && [ "${!#}" = kinhin-probe-listener ]; then
              echo "$KINHIN_STUB_USER" > "\(state.path)/owner-$4"
              exit 0
            fi
            host="${@: -2:1}"; port="${@: -1}"
            owner="$(cat "\(state.path)/owner-$port" 2>/dev/null)"
            if [ "$owner" = "$KINHIN_STUB_USER" ]; then \(ownWorks ? "exit 0" : "exit 1"); fi
            if [ -f "\(state.path)/rules" ] && \(enforces ? "true" : "false"); then exit 1; fi
            exit 0
            """)
    }

    private func script(_ runners: Int = 2) -> String {
        RunnerBootstrap.runnerUserNetworkRulesScript(runnerCount: runners)
    }

    // MARK: - Shape

    func testTheScriptIsValidBashForEveryRunnerCount() throws {
        for count in 0...8 {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-n", "-c", script(count)]
            try process.runWithClearSignalMask()
            process.waitForExit()
            XCTAssertEqual(process.terminationStatus, 0, "runnerCount \(count)")
        }
    }

    func testTheScriptNamesNoCommandByAbsolutePathThroughSudo() {
        XCTAssertNil(script(3).firstMatch(of: /sudo (-[a-z] )*(-u \S+ )?\//), "the stand-in sudo would refuse it")
    }

    func testOneRunnerNeedsNoRulesAndTouchesNothing() throws {
        try macGuest()
        let result = try run(script(1))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.log.isEmpty, "\(result.log)")
    }

    // MARK: - Rules

    func testEveryRunnerGetsAnOutgoingTagAndAnIncomingDropForTheOthers() throws {
        try macGuest(users: 3)
        let result = try run(script(3))
        XCTAssertEqual(result.status, 0, result.stderr)
        let rules = try String(contentsOf: state.appendingPathComponent("rules"), encoding: .utf8)
            .split(separator: "\n").map(String.init)
        XCTAssertEqual(rules.count, 6, "\(rules)")
        XCTAssertTrue(
            rules.contains("pass out quick on lo0 proto { tcp udp } from any to any user 601 tag KINHIN_R1 no state"))
        XCTAssertTrue(
            rules.contains(
                "block drop in quick on lo0 proto { tcp udp } from any to any tagged KINHIN_R1 user { 602 603 }"))
        XCTAssertTrue(
            rules.contains(
                "block drop in quick on lo0 proto { tcp udp } from any to any tagged KINHIN_R3 user { 601 602 }"))
        // Only lo0: the internet, DNS, DHCP and SSH on en0 are never matched, and no rule blocks a user's own traffic.
        XCTAssertTrue(rules.allSatisfy { $0.contains(" on lo0 ") }, "\(rules)")
        XCTAssertFalse(rules.contains { $0.contains("block") && !$0.contains("tagged") })
    }

    func testTheRulesLoadIntoAnAnchorAfterTheStockRulesAndNothingIsFlushed() throws {
        try macGuest()
        let result = try run(script())
        XCTAssertEqual(result.status, 0, result.stderr)
        let pf = result.log.filter { $0.hasPrefix("pfctl") }
        XCTAssertEqual(pf.first, "pfctl -f /etc/pf.conf")
        XCTAssertEqual(pf[1], "pfctl -E")
        XCTAssertEqual(pf[2], "pfctl -a \(RunnerBootstrap.runnerNetworkAnchor) -f -")
        XCTAssertFalse(pf.contains { $0.contains(" -F") || $0.contains(" -d") }, "\(pf)")
    }

    func testBothLoopbackAndTheVMAddressAreProbedInBothDirections() throws {
        try macGuest()
        let result = try run(script())
        XCTAssertEqual(result.status, 0, result.stderr)
        let connects = result.log.filter { $0.hasPrefix("perl") && !$0.contains("kinhin-probe-listener") }
        for host in ["127.0.0.1", "192.168.64.5"] {
            for port in ["49401", "49402"] {
                XCTAssertEqual(connects.filter { $0.hasSuffix(" \(host) \(port)") }.count, 2, "\(host) \(port)")
            }
        }
    }

    func testWithoutAVMAddressLoopbackIsProbedAloneWithAWarning() throws {
        try macGuest(address: "")
        let result = try run(script())
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.stderr.contains("warning"), result.stderr)
    }

    // MARK: - Fail closed

    func testRulesThatDoNotSeparateTheUsersFailTheScript() throws {
        try macGuest(enforces: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("still reaches"), result.stderr)
        XCTAssertTrue(result.stderr.contains("refusing to share"), result.stderr)
    }

    func testRulesThatBreakAUsersOwnLoopbackFailTheScript() throws {
        try macGuest(ownWorks: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("lost its own loopback"), result.stderr)
    }

    func testPfRefusingTheRulesFailsBeforeAnyProbe() throws {
        try macGuest(loads: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("pf refused"), result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("perl") })
    }

    func testAMissingRunnerUserFailsBeforePfIsTouched() throws {
        try macGuest(users: 1)
        let result = try run(script(2))
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("kinhin-r2 does not exist"), result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("pfctl") })
    }

    func testAFailedProbeStopsTheListenersBeforeExiting() throws {
        try macGuest(enforces: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.log.contains { $0.hasPrefix("pkill -f kinhin-probe-[l]istener") }, "\(result.log)")
    }

    // MARK: - Linux

    func testLinuxGetsAWarningAndNoRulesBecauseNftCannotExpressIt() throws {
        try macGuest()
        try stub("uname", "echo Linux")
        let result = try run(script())
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.stderr.contains("share one network stack"), result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("pfctl") || $0.hasPrefix("nft") || $0.hasPrefix("perl") })
    }
}

final class StrictSharedGuestPrefixTests: XCTestCase {
    func testThePrefixCreatesUsersBeforeTheRulesAndKeepsThemOutOfDocker() throws {
        let prefix = RunnerBootstrap.strictSharedGuestPrefix(runnerCount: 2)
        let user = try XCTUnwrap(prefix.range(of: "kinhin-r2"))
        let rules = try XCTUnwrap(prefix.range(of: RunnerBootstrap.runnerNetworkAnchor))
        XCTAssertLessThan(user.lowerBound, rules.lowerBound)
        XCTAssertTrue(prefix.contains("KINHIN_NO_DOCKER_GROUP=1"))
        XCTAssertTrue(RunnerBootstrap.createRunnerUserScript(.init(index: 1)).contains("KINHIN_NO_DOCKER_GROUP"))
    }

    func testOnlyStrictGetsThePrefixInTheRegistrationScript() throws {
        // The prefix is wired by TartRuntime.registrationScript for strict with several runners only.
        XCTAssertFalse(RunnerBootstrap.strictSharedGuestPrefix(runnerCount: 1).contains("pfctl -E"))
    }
}
