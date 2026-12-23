import KinhinTestSupport
import XCTest

@testable import KinhinKit

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Every forge's registration script is built from values an operator or a forge supplies (tokens, runner names,
/// labels, URLs). Pushed through each generator, a hostile value must stay inert: the script parses, and the value
/// only ever appears inside single quotes (where nothing expands). The mac registration flows are also run with
/// stubbed agents to prove the value reaches the agent as one literal argument.
final class RunnerBootstrapHostileInputTests: XCTestCase {
    /// Every value carries `PWN` so a leak outside quotes is found by text search.
    private static let hostile: [String] = [
        "it's PWN",
        "$(touch /tmp/kinhin-PWN)",
        "`touch /tmp/kinhin-PWN`",
        "a; rm -rf ~ #PWN",
        "line1\nPWN line2",
        "'; rm -rf /; echo 'PWN",
        "\"; id; echo \"PWN",
        "${HOME}PWN$HOME $((1+1))",
        "naïve-ユニコード-🙂-PWN",
        "back\\slash\\'PWN",
        "tab\tPWN  space",
        "--flag=PWN",
        "EOF\nPWN\nEOF",
        String(repeating: "PWN-long-", count: 3000),
    ]

    // MARK: lexing

    /// The text of `script` a shell would still act on: single-quoted spans are dropped, comment lines are dropped,
    /// and inside double quotes only what follows an unescaped `$` or backtick is kept (plain text there is inert).
    static func unquoted(_ script: String) -> String {
        var out = ""
        var inSingle = false
        var inDouble = false
        var escaped = false
        var expanding = 0
        var lineStart = true
        var comment = false
        // Inside `"$( … )"` the quotes are real quotes again.
        var substitution = 0
        var nestedSingle = false
        var nestedEscaped = false
        var liveDollar = false
        for char in script {
            defer { if !inDouble || char != "$" { liveDollar = false } }
            if char == "\n" {
                comment = false
                lineStart = true
                if !inSingle && !inDouble { out.append(char) }
                if inDouble { expanding = max(0, expanding - 1) }
                continue
            }
            if comment { continue }
            if inSingle {
                if char == "'" { inSingle = false }
                continue
            }
            defer { if char != " " && char != "\t" { lineStart = false } }
            if escaped {
                escaped = false
                if !inDouble { out.append(char) }
                continue
            }
            if inDouble, substitution > 0 {
                if nestedSingle {
                    if char == "'" { nestedSingle = false }
                } else if nestedEscaped {
                    nestedEscaped = false
                } else if char == "\\" {
                    nestedEscaped = true
                } else if char == "'" {
                    nestedSingle = true
                } else if char == "(" {
                    substitution += 1
                } else if char == ")" {
                    substitution -= 1
                } else {
                    out.append(char)
                }
                continue
            }
            if inDouble {
                if liveDollar, char == "(" {
                    substitution = 1
                    continue
                }
                switch char {
                case "\\": escaped = true
                case "\"": inDouble = false; expanding = 0
                case "$", "`":
                    expanding = 200
                    liveDollar = char == "$"
                    out.append(char)
                default:
                    if expanding > 0 {
                        expanding -= 1
                        out.append(char)
                    }
                }
                continue
            }
            switch char {
            case "\\": escaped = true
            case "'": inSingle = true
            case "\"": inDouble = true
            case "#" where lineStart: comment = true
            default: out.append(char)
            }
        }
        return out
    }

    private func assertInert(_ script: String, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let live = Self.unquoted(script)
        XCTAssertFalse(
            live.contains("PWN"), "\(label): a hostile value is live outside single quotes", file: file, line: line)
        XCTAssertTrue(script.contains("PWN"), "\(label): the value is not in the script at all", file: file, line: line)
    }

    private func assertParses(_ script: String, _ label: String, file: StaticString = #filePath, line: UInt = #line)
        throws
    {
        for shell in ["/bin/bash"] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: shell)
            process.arguments = ["-n"]
            let input = Pipe()
            let errors = Pipe()
            process.standardInput = input
            process.standardError = errors
            process.standardOutput = FileHandle.nullDevice
            try process.runWithClearSignalMask()
            _ = signal(SIGPIPE, SIG_IGN)
            try input.fileHandleForWriting.write(contentsOf: Data(script.utf8))
            try input.fileHandleForWriting.close()
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitForExit()
            XCTAssertEqual(process.terminationStatus, 0, "\(label): \(shell) -n: \(message)", file: file, line: line)
        }
    }

    // MARK: generators

    /// Every registration script generator, called with one hostile value in every user-supplied slot.
    private func scripts(for value: String) -> [(String, String)] {
        let runners = [(name: value, token: value), (name: "second", token: value)]
        let bundles = [(name: value, bundle: value)]
        var all: [(String, String)] = []
        func add(_ label: String, _ script: String) { all.append((label, script)) }

        // GitHub and Gitea: macOS and Linux, shared and isolated users, sandboxed.
        for count in [1, 3] {
            for isolated in [true, false] {
                add(
                    "github mac \(count)/\(isolated)",
                    RunnerBootstrap.registrationScript(
                        configureURL: value, token: value, labels: [value, "x"], ephemeral: true, name: value,
                        runnerCount: count, isolatedUsers: isolated))
                add(
                    "github linux \(count)/\(isolated)",
                    RunnerBootstrap.linuxGitHubRegistrationScript(
                        configureURL: value, token: value, labels: [value, "x"], ephemeral: false, name: value,
                        runnerCount: count, isolatedUsers: isolated))
                add(
                    "gitea mac \(count)/\(isolated)",
                    RunnerBootstrap.giteaRegistrationScript(
                        instance: value, token: value, labels: [value], name: value, runnerCount: count,
                        isolatedUsers: isolated))
                add(
                    "gitea linux \(count)/\(isolated)",
                    RunnerBootstrap.linuxGiteaRegistrationScript(
                        instance: value, token: value, labels: [value], name: value, runnerCount: count,
                        isolatedUsers: isolated))
            }
        }
        add(
            "github mac sandbox",
            RunnerBootstrap.registrationScript(
                configureURL: value, token: value, labels: [value], ephemeral: true, name: value, runnerCount: 2,
                sandbox: true))
        add(
            "github linux sandbox",
            RunnerBootstrap.linuxGitHubRegistrationScript(
                configureURL: value, token: value, labels: [value], ephemeral: true, name: value, runnerCount: 2,
                sandbox: true))
        add(
            "gitea linux sandbox",
            RunnerBootstrap.linuxGiteaRegistrationScript(
                instance: value, token: value, labels: [value], name: value, runnerCount: 2, sandbox: true))
        add("github mac jit", RunnerBootstrap.jitRegistrationScript(encodedJitConfig: value, name: value))
        add("github linux jit", RunnerBootstrap.linuxJitRegistrationScript(encodedJitConfig: value, name: value))

        // GitLab.
        add(
            "gitlab",
            RunnerBootstrap.gitlabRegistrationScript(
                instance: value, runners: runners, binary: "$HOME/gitlab-runner/gitlab-runner",
                baseDir: "$HOME/gitlab-runner"))
        add(
            "gitlab isolated",
            RunnerBootstrap.isolatedGitLabRegistrationScript(
                instance: value, runners: runners, installedBinary: "/opt/gitlab-runner/gitlab-runner"))
        add(
            "gitlab sandboxed",
            RunnerBootstrap.sandboxedGitLabScript(instance: value, runners: runners, binary: "/opt/gitlab-runner"))

        // Buildkite.
        add(
            "buildkite",
            RunnerBootstrap.buildkiteRegistrationScript(
                token: value, tags: [value, "queue=x"], runnerNames: [value, "second"],
                binary: "$HOME/buildkite-agent/buildkite-agent", baseDir: "$HOME/buildkite-agent"))
        add(
            "buildkite isolated",
            RunnerBootstrap.isolatedBuildkiteRegistrationScript(
                token: value, tags: [value], runnerNames: [value, "second"], agentSource: "/opt/buildkite-agent"))
        add(
            "buildkite sandboxed",
            RunnerBootstrap.sandboxedBuildkiteScript(
                token: value, tags: [value], runnerNames: [value, "second"], ephemeral: true,
                binary: "/opt/buildkite-agent/buildkite-agent"))

        // Azure DevOps.
        for copy in [RunnerBootstrap.AgentCopy.apfsClone, .archive] {
            add(
                "azure \(copy)",
                RunnerBootstrap.azureRegistrationScript(
                    organization: value, token: value, pool: value, runnerNames: [value, "second"],
                    capabilities: ["KINHIN=\(value)"], template: "$HOME/azure-agent", baseDir: "$HOME/azure-agents",
                    copy: copy))
        }
        add(
            "azure isolated",
            RunnerBootstrap.isolatedAzureRegistrationScript(
                organization: value, token: value, pool: value, runnerNames: [value, "second"],
                capabilities: ["KINHIN=\(value)"], templateDirectory: "/opt/azure-agent"))
        add(
            "azure sandboxed",
            RunnerBootstrap.sandboxedAzureScript(
                organization: value, token: value, pool: value, runnerNames: [value, "second"],
                capabilities: ["KINHIN=\(value)"], template: "/opt/azure-agent", ephemeral: true))

        // Bitbucket.
        add(
            "bitbucket",
            RunnerBootstrap.bitbucketRegistrationScript(
                runners: bundles, runtime: "linux-shell", runnerCommand: "/opt/bitbucket/bin/start.sh",
                baseDir: "/opt/bitbucket-runners"))
        add(
            "bitbucket isolated",
            RunnerBootstrap.isolatedBitbucketRegistrationScript(
                runners: bundles, runtime: "linux-shell", templateDirectory: "/opt/bitbucket"))
        add(
            "bitbucket sandboxed",
            RunnerBootstrap.sandboxedBitbucketScript(runners: bundles, template: "/opt/bitbucket"))
        return all
    }

    func testEveryGeneratorParsesWithHostileValues() throws {
        for value in Self.hostile {
            for (label, script) in scripts(for: value) {
                try assertParses(script, "\(label) [\(value.prefix(20).debugDescription)]")
            }
        }
    }

    func testEveryGeneratorKeepsHostileValuesInsideSingleQuotes() {
        for value in Self.hostile {
            for (label, script) in scripts(for: value) {
                assertInert(script, "\(label) [\(value.prefix(20).debugDescription)]")
            }
        }
    }

    // MARK: executed with stubs

    private func run(_ script: String, home: URL) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", script]
        process.currentDirectoryURL = home
        // An empty PATH: nothing the script injects can find a program, only the stubs it names by path run.
        process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.runWithClearSignalMask()
        process.waitForExit()
        return process.terminationStatus
    }

    /// A fake runner install under `home` whose `config.sh` records its arguments, NUL separated.
    private func installStubs(in home: URL) throws -> URL {
        let directory = home.appendingPathComponent("actions-runner")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let log = home.appendingPathComponent("args.log")
        let config = directory.appendingPathComponent("config.sh")
        // The token arrives in the environment (`githubConfigCommand`), recorded after the arguments.
        try """
        #!/bin/bash
        printf '%s\\0' "$@" >> '\(log.path)'
        printf '%s\\0%s\\0' ACTIONS_RUNNER_INPUT_TOKEN "${ACTIONS_RUNNER_INPUT_TOKEN-}" >> '\(log.path)'
        printf '\\0--\\0' >> '\(log.path)'

        """.write(to: config, atomically: true, encoding: .utf8)
        let run = directory.appendingPathComponent("run.sh")
        try "#!/bin/bash\nexit 0\n".write(to: run, atomically: true, encoding: .utf8)
        for file in [config, run] {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        return log
    }

    func testTheMacRegistrationReachesTheAgentAsLiteralArguments() throws {
        for value in Self.hostile.dropLast() {  // the very long value is covered by the parse test
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("boot-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: home) }
            let log = try installStubs(in: home)
            let script = RunnerBootstrap.registrationScript(
                configureURL: value, token: value, labels: [value, "x"], ephemeral: true, name: value)

            XCTAssertEqual(try run(script, home: home), 0, "[\(value.prefix(20).debugDescription)]")
            let words = try Data(contentsOf: log).split(separator: 0, omittingEmptySubsequences: false)
                .map { String(decoding: $0, as: UTF8.self) }
            func argument(after flag: String) -> String? {
                words.firstIndex(of: flag).flatMap { words.indices.contains($0 + 1) ? words[$0 + 1] : nil }
            }
            XCTAssertEqual(argument(after: "--url"), value)
            XCTAssertEqual(argument(after: "ACTIONS_RUNNER_INPUT_TOKEN"), value)
            XCTAssertFalse(words.contains("--token"), "the token must not be passed as an argument")
            XCTAssertEqual(argument(after: "--name"), value)
            XCTAssertEqual(argument(after: "--labels"), "\(value),x")
            XCTAssertFalse(
                FileManager.default.fileExists(atPath: "/tmp/kinhin-PWN"), "a command substitution ran")
        }
    }

    // MARK: version strings and the cache address

    /// The install scripts echo `v<version> installed` inside double quotes; the version comes from a release feed,
    /// so only a plain dotted version may reach them.
    func testAHostileReleaseTagIsRejectedBeforeItReachesAnInstallScript() {
        for tag in [
            "v1.2.3\";touch PWN;\"", "v1.2.3$(id)", "v1.2.3`id`", "v1.2.3\n", "v1.2.3 rm", "$(id)", "v1.2.3\";",
        ] {
            let data = Data("{\"tag_name\": \(String(decoding: try! JSONEncoder().encode(tag), as: UTF8.self))}".utf8)
            XCTAssertThrowsError(try RunnerVersionResolver.stableTag(from: data, feed: "x", fallback: "1.0.0"), tag)
        }
    }

    func testTheCacheAddressMustBeAnIPv4AddressBeforeItIsSplicedIntoAScript() throws {
        let hostile = [
            "10.0.0.1x$(id)", "10.0.0.1;touch PWN", "$(id)", "`id`", "10.0.0.1'; echo '", "a b", "10.0.0", "300.1.1.1",
            "::1", "",
        ]
        for address in hostile {
            let json = """
                [{"status": {"state": "running", "networks": [{"ipv4Address": \(Self.jsonString(address + "/24"))}]}}]
                """
            let inspection = try DockerRegistryCache.parseInspection(json)
            XCTAssertNil(inspection?.address, "address \(address.debugDescription) must not be accepted")
        }
        let good = try DockerRegistryCache.parseInspection(
            #"[{"status": {"state": "running", "networks": [{"ipv4Address": "192.168.64.5/24"}]}}]"#)
        XCTAssertEqual(good?.address, "192.168.64.5")
    }

    private static func jsonString(_ value: String) -> String {
        String(decoding: (try? JSONEncoder().encode(value)) ?? Data(), as: UTF8.self)
    }
}
