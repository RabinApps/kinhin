import XCTest

@testable import KinhinKit

/// `runnerUserNetworkRulesScript` run for real against stand-ins for everything that would touch a guest (`sudo`,
/// `pfctl`, `launchctl`, `ifconfig`, `perl`, `pkill`, `id`, `uname`, `ipconfig`, `sleep`, ...). The stand-in `sudo`
/// refuses a command given by absolute path, so no real `pfctl` or `launchctl` can run, and `PATH` holds only the
/// stand-ins and the shell's own tools. The stand-in network is a model: a connection between two runner users is
/// refused when the rules were loaded and `enforces` is true; non-runner traffic (admin) is always allowed, which is
/// how a gatekeeper that does not behave as the script believes is simulated. Whether the real gatekeeper behaves
/// that way is `RunnerUsersNetworkHostileLiveTests`, not run here.
final class StrictGuestNetworkScriptTests: XCTestCase {
    private var scratch: URL!
    private var bin: URL { scratch.appendingPathComponent("bin") }
    private var log: URL { scratch.appendingPathComponent("log") }
    private var state: URL { scratch.appendingPathComponent("state") }
    private var ready: URL { state.appendingPathComponent("ready") }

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
        process.environment = [
            "PATH": bin.path + ":/usr/bin:/bin",
            "KINHIN_NETGATE_READY_FILE": ready.path,
        ]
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
    /// loaded rules separate two runner users. `ownWorks`: whether a user still reaches its own listener.
    /// `aliasWorks`: whether adding a missing proxy alias succeeds. `bootstrapOK`: whether `launchctl bootstrap`
    /// succeeds. `writesReady`: whether the daemon creates its ready file. `bootoutTouchesReady`: whether the old daemon
    /// writes the ready file while it is stopped (a stale file the script must not accept).
    private func macGuest(
        users: Int = 2, loads: Bool = true, enforces: Bool = true, ownWorks: Bool = true,
        aliasWorks: Bool = true, address: String = "192.168.64.5", bootstrapOK: Bool = true,
        writesReady: Bool = true, bootoutTouchesReady: Bool = false
    ) throws {
        try stubSudo()
        try stub("uname", "echo Darwin")
        try stub("sleep", "case \"$1\" in 1) /bin/sleep 0.1 ;; esac")
        try stub("pkill", "true")
        try stub("nft", "exit 99")
        try stub("rm", "/bin/rm \"$@\"")
        try stub("mkdir", "exit 0")
        try stub("chown", "exit 0")
        try stub("chmod", "exit 0")
        try stub("tee", "cat >/dev/null")
        try stub(
            "ifconfig",
            """
            case "$*" in
              "lo0")
                echo "lo0: flags=8049<UP,LOOPBACK,RUNNING,MULTICAST> mtu 16384"
                [ -f "\(state.path)/alias-v4" ] && echo " inet \(RunnerBootstrap.runnerNetworkProxyV4) netmask 0xff000000"
                [ -f "\(state.path)/alias-v6" ] && echo " inet6 \(RunnerBootstrap.runnerNetworkProxyV6) prefixlen 128"
                exit 0 ;;
              "lo0 alias \(RunnerBootstrap.runnerNetworkProxyV4)")
                \(aliasWorks ? "if [ -f \"\(state.path)/alias-v4\" ]; then echo 'ifconfig: ioctl (SIOCAIFADDR): File exists' >&2; exit 1; fi; touch \"\(state.path)/alias-v4\"; exit 0" : "exit 1") ;;
              "lo0 inet6 alias \(RunnerBootstrap.runnerNetworkProxyV6)")
                \(aliasWorks ? "if [ -f \"\(state.path)/alias-v6\" ]; then echo 'ifconfig: ioctl (SIOCAIFADDR): File exists' >&2; exit 1; fi; touch \"\(state.path)/alias-v6\"; exit 0" : "exit 1") ;;
            esac
            exit 1
            """)
        try stub("ipconfig", address.isEmpty ? "exit 1" : "echo \(address)")
        try stub(
            "id",
            """
            if [ "$1" = -un ]; then echo admin; exit 0; fi
            if [ "$1" = -u ]; then
              n="${2#kinhin-r}"
              case "$2" in kinhin-r[1-9]) [ "$n" -le \(users) ] && echo $((600 + n)) && exit 0 ;; esac
            fi
            exit 1
            """)
        try stub(
            "launchctl",
            """
            case "$*" in
              "bootout system/\(RunnerBootstrap.runnerNetworkGatekeeperLabel)")
                \(bootoutTouchesReady ? "touch \"\(ready.path)\"" : "true")
                exit 0 ;;
              "bootstrap system \(RunnerBootstrap.runnerNetworkGatekeeperPlistPath)")
                \(bootstrapOK ? (writesReady ? "touch \"\(ready.path)\"; exit 0" : "exit 0") : "exit 1") ;;
            esac
            exit 0
            """)
        try stub(
            "pfctl",
            """
            case "$*" in
              "-f /etc/pf.conf"|"-E") exit 0 ;;
              "-a \(RunnerBootstrap.runnerNetworkAnchor) -F all")
                /bin/rm -f "\(state.path)/rules"; exit 0 ;;
              "-a \(RunnerBootstrap.runnerNetworkAnchor) -f -")
                \(loads ? "cat > \"\(state.path)/rules\"; exit 0" : "cat >/dev/null; exit 1") ;;
              "-a \(RunnerBootstrap.runnerNetworkAnchor) -sr"|"-a \(RunnerBootstrap.runnerNetworkAnchor) -sn") cat "\(state.path)/rules" 2>/dev/null; exit 0 ;;
            esac
            exit 64
            """)
        // Listener: remember who owns the port. Client: the model of the network. Admin traffic (either end not a
        // runner user) is always allowed.
        try stub(
            "perl",
            """
            if [ "${!#}" = kinhin-probe-listener ]; then
              port="${@: -2:1}"
              echo "$KINHIN_STUB_USER" > "\(state.path)/owner-$port"
              exit 0
            fi
            host="${@: -2:1}"; port="${@: -1}"
            owner="$(cat "\(state.path)/owner-$port" 2>/dev/null)"
            me="$KINHIN_STUB_USER"
            is_runner() { case "$1" in kinhin-r*) return 0 ;; *) return 1 ;; esac; }
            if [ "$owner" = "$me" ]; then \(ownWorks ? "exit 0" : "exit 1"); fi
            if ! is_runner "$me" || ! is_runner "$owner"; then exit 0; fi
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

    func testTheGatekeeperSourceIsEmbeddedAndTheDaemonRunsOnBothProxyAliases() {
        let text = script(2)
        XCTAssertFalse(RunnerBootstrap.runnerNetworkGatekeeperSource.isEmpty)
        XCTAssertTrue(text.contains(RunnerBootstrap.runnerNetworkProxyV4))
        XCTAssertTrue(text.contains(RunnerBootstrap.runnerNetworkProxyV6))
        XCTAssertTrue(text.contains("\(RunnerBootstrap.runnerNetworkProxyPort)"))
        XCTAssertTrue(text.contains(RunnerBootstrap.runnerNetworkGatekeeperPath))
        XCTAssertTrue(text.contains(RunnerBootstrap.runnerNetworkGatekeeperPlistPath))
        XCTAssertTrue(text.contains(RunnerBootstrap.runnerNetworkGatekeeperLabel))
        let daemon = RunnerBootstrap.runnerNetworkGatekeeperSource
        XCTAssertTrue(daemon.contains("my $PROXY_V4 = '\(RunnerBootstrap.runnerNetworkProxyV4)';"))
        XCTAssertTrue(daemon.contains("my $PROXY_V6 = '\(RunnerBootstrap.runnerNetworkProxyV6)';"))
        XCTAssertTrue(daemon.contains("my $PROXY_PORT = \(RunnerBootstrap.runnerNetworkProxyPort);"))
        XCTAssertTrue(daemon.contains("my $READY_FILE = '\(RunnerBootstrap.runnerNetworkGatekeeperReadyPath)';"))
    }

    func testOneRunnerNeedsNoRulesAndTouchesNothing() throws {
        try macGuest()
        let result = try run(script(1))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.log.isEmpty, "\(result.log)")
    }

    // MARK: - Rules

    func testEveryRunnerGetsRedirectAndGuardRulesForTcpAndUdpIPv4AndIPv6() throws {
        try macGuest(users: 3)
        let result = try run(script(3))
        XCTAssertEqual(result.status, 0, result.stderr)
        let rules = try String(contentsOf: state.appendingPathComponent("rules"), encoding: .utf8)
            .split(separator: "\n").map(String.init)
        XCTAssertEqual(rules.count, 17, "\(rules)")
        for line in [
            "no rdr on lo0 inet proto { tcp udp } from 127.0.0.254 to any",
            "no rdr on lo0 inet proto { tcp udp } from any to 127.0.0.254",
            "no rdr on lo0 inet6 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any",
            "no rdr on lo0 inet6 proto { tcp udp } from any to fd6b:696e:6869:6e00::1",
            "rdr on lo0 inet proto { tcp udp } from any to any -> 127.0.0.254 port 45999",
            "rdr on lo0 inet6 proto { tcp udp } from any to any -> fd6b:696e:6869:6e00::1 port 45999",
            "pass out quick on lo0 proto { tcp udp } from 127.0.0.254 to any user root",
            "pass out quick on lo0 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any user root",
            "pass out quick on lo0 proto udp from 127.0.0.254 to 127.0.0.254",
            "pass out quick on lo0 proto udp from fd6b:696e:6869:6e00::1 to fd6b:696e:6869:6e00::1",
            "block drop out quick on lo0 proto { tcp udp } from 127.0.0.254 to any",
            "block drop out quick on lo0 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any",
            "pass in quick on lo0 proto { tcp udp } from any to 127.0.0.254 user root",
            "pass in quick on lo0 proto { tcp udp } from any to fd6b:696e:6869:6e00::1 user root",
            "block drop in quick on lo0 proto { tcp udp } from any to 127.0.0.254",
            "block drop in quick on lo0 proto { tcp udp } from any to fd6b:696e:6869:6e00::1",
            "pass quick on lo0 proto { tcp udp } from any to any",
        ] {
            XCTAssertTrue(rules.contains(line), "missing rule: \(line)\n\(rules)")
        }
        XCTAssertTrue(rules.allSatisfy { $0.contains(" on lo0 ") }, "\(rules)")
    }

    func testTheGatekeeperIsInstalledAsARootLaunchDaemonBeforePfLoads() throws {
        try macGuest()
        let result = try run(script())
        XCTAssertEqual(result.status, 0, result.stderr)
        let launchd = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("launchctl bootstrap system ") })
        let pfLoad = try XCTUnwrap(
            result.log.firstIndex { $0.hasPrefix("pfctl -a \(RunnerBootstrap.runnerNetworkAnchor) -f -") })
        XCTAssertLessThan(launchd, pfLoad, "the daemon must start before pf redirects traffic to it\n\(result.log)")
        XCTAssertTrue(
            result.log.contains { $0.contains("tee \(RunnerBootstrap.runnerNetworkGatekeeperPath)") }, "\(result.log)")
        XCTAssertTrue(
            result.log.contains { $0.contains("tee \(RunnerBootstrap.runnerNetworkGatekeeperPlistPath)") },
            "\(result.log)")
        XCTAssertTrue(
            result.log.contains { $0 == "ifconfig lo0 alias \(RunnerBootstrap.runnerNetworkProxyV4)" }, "\(result.log)")
        XCTAssertTrue(
            result.log.contains { $0 == "ifconfig lo0 inet6 alias \(RunnerBootstrap.runnerNetworkProxyV6)" },
            "\(result.log)")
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

    func testIPv4IPv6AndTheVMAddressAreProbedWithTcpAndUdp() throws {
        try macGuest()
        let result = try run(script())
        XCTAssertEqual(result.status, 0, result.stderr)
        let connects = result.log.filter { $0.hasPrefix("perl") && !$0.contains("kinhin-probe-listener") }
        for host in ["127.0.0.1", "::1", "192.168.64.5"] {
            for port in ["49401", "49402"] {
                let probes = connects.filter { $0.hasSuffix(" \(host) \(port)") }
                XCTAssertEqual(probes.count, 2, "each runner probes \(host):\(port) once: own and cross\n\(result.log)")
            }
        }
        let listeners = result.log.filter { $0.hasPrefix("perl") && $0.contains("kinhin-probe-listener") }
        XCTAssertTrue(listeners.contains { $0.hasSuffix(" 0.0.0.0 49401 kinhin-probe-listener") }, "\(listeners)")
        XCTAssertTrue(listeners.contains { $0.hasSuffix(" ::1 49401 kinhin-probe-listener") }, "\(listeners)")
        XCTAssertTrue(listeners.contains { $0.hasSuffix(" 0.0.0.0 49402 kinhin-probe-listener") }, "\(listeners)")
        XCTAssertTrue(listeners.contains { $0.hasSuffix(" ::1 49402 kinhin-probe-listener") }, "\(listeners)")
    }

    func testEveryRunnerIsProbedWhenThereAreMoreThanTwo() throws {
        try macGuest(users: 3)
        let result = try run(script(3))
        XCTAssertEqual(result.status, 0, result.stderr)
        let listeners = result.log.filter { $0.hasPrefix("perl") && $0.contains("kinhin-probe-listener") }
        let connects = result.log.filter { $0.hasPrefix("perl") && !$0.contains("kinhin-probe-listener") }
        for port in ["49401", "49402", "49403"] {
            XCTAssertTrue(listeners.contains { $0.hasSuffix(" 0.0.0.0 \(port) kinhin-probe-listener") }, "\(listeners)")
            XCTAssertTrue(listeners.contains { $0.hasSuffix(" ::1 \(port) kinhin-probe-listener") }, "\(listeners)")
            for host in ["127.0.0.1", "::1", "192.168.64.5"] {
                let probes = connects.filter { $0.hasSuffix(" \(host) \(port)") }
                XCTAssertEqual(
                    probes.count, 3,
                    "all three runners probe \(host):\(port) (own and the two cross-runners)\n\(result.log)"
                )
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

    func testAFailureAfterPfLoadsStopsTheGatekeeperAndFlushesTheRules() throws {
        try macGuest(enforces: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(
            result.log.contains { $0 == "pfctl -a \(RunnerBootstrap.runnerNetworkAnchor) -F all" }, "\(result.log)")
        XCTAssertGreaterThanOrEqual(
            result.log.filter {
                $0 == "launchctl bootout system/\(RunnerBootstrap.runnerNetworkGatekeeperLabel)"
            }.count,
            2, "the initial bootout and the cleanup bootout\n\(result.log)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: ready.path), "the ready file must not be left behind")
    }

    func testAnExistingProxyAliasIsAcceptedOnARerun() throws {
        try macGuest()
        let first = try run(script())
        XCTAssertEqual(first.status, 0, first.stderr)
        let second = try run(script())
        XCTAssertEqual(second.status, 0, second.stderr)
        XCTAssertTrue(second.log.contains { $0 == "ifconfig lo0" }, "\(second.log)")
    }

    func testAProxyAliasThatCannotBeAddedFailsClosed() throws {
        try macGuest(aliasWorks: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("could not add the proxy alias"), result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("launchctl bootstrap") })
        XCTAssertFalse(result.log.contains { $0.hasPrefix("pfctl") })
    }

    func testAStaleReadyFileFromTheOldDaemonDoesNotLookLikeSuccess() throws {
        try macGuest(writesReady: false, bootoutTouchesReady: true)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("did not start"), result.stderr)
    }

    func testAGatekeeperThatDoesNotStartFailsBeforePfLoads() throws {
        try macGuest(bootstrapOK: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("could not start the network gatekeeper"), result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("pfctl") })
    }

    func testAGatekeeperThatDoesNotBecomeReadyFailsBeforePfLoads() throws {
        try macGuest(writesReady: false)
        let result = try run(script())
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.stderr.contains("did not start"), result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("pfctl") })
    }

    // MARK: - Linux

    func testLinuxGetsAWarningAndNoRulesBecauseNftCannotExpressIt() throws {
        try macGuest()
        try stub("uname", "echo Linux")
        let result = try run(script())
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.stderr.contains("share one network stack"), result.stderr)
        XCTAssertFalse(
            result.log.contains {
                $0.hasPrefix("pfctl") || $0.hasPrefix("nft") || $0.hasPrefix("perl") || $0.hasPrefix("launchctl")
            })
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
