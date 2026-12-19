#if canImport(CryptoKit)
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#else
import Crypto
#endif
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif
import E2ESupport
import Foundation
import Testing

/// `kinhin task` through the real binary. Secrets come from the environment (`KINHIN_TOKEN_STORE=env`), under item
/// names no real install has, so the Keychain is never involved.
private enum TaskE2E {
    /// An Ubuntu that is already local, so nothing is ever pulled.
    static let image = "ubuntu:24.04"

    /// `KINHIN_E2E_SRT` names an `srt` that is not on PATH.
    static let srt: String? = E2E.flag("KINHIN_E2E_SRT")
    static let srtAvailable =
        srt.map { FileManager.default.isExecutableFile(atPath: $0) }
        ?? Shell.available("srt")

    static let containerReady =
        E2E.appleContainerAvailable && Shell.available("container", ["image", "inspect", image])

    /// A sandbox whose config holds `tasks` (YAML list entries) and one account whose forge is never reached.
    static func sandbox(tasks: (Sandbox) -> String) throws -> Sandbox {
        let sandbox = try Sandbox()
        sandbox.setToken("e2e-placeholder-token", account: "gitea")
        if let srt {
            let directory = URL(fileURLWithPath: srt).deletingLastPathComponent().path
            sandbox.setEnvironment("PATH", directory + ":" + (Shell.baseEnvironment()["PATH"] ?? ""))
        }
        try sandbox.writeConfig(
            """
            version: 1
            accounts:
              - name: gitea
                forge: gitea
                scope: "e2e/demo"
                instance: "http://localhost:1"
                allow_insecure_http: true
            min_runners: 0
            max_runners: 2
            container:
              image: "\(image)"
              cpus: 2
              memory_gb: 2
            tasks:
            \(tasks(sandbox))
            """)
        return sandbox
    }

    static func task(_ name: String, runtime: String, secrets: [String: String] = [:], run: String) -> String {
        var lines = ["  - name: \(name)", "    runtime: \(runtime)", "    timeout: 5m"]
        if runtime == "container" { lines.append("    image: \"\(image)\"") }
        if !secrets.isEmpty {
            lines.append("    secrets:")
            lines += secrets.sorted { $0.key < $1.key }.map { "      \($0.key): \($0.value)" }
        }
        lines.append("    run: |")
        lines += run.split(separator: "\n", omittingEmptySubsequences: false).map { "      \($0)" }
        return lines.joined(separator: "\n")
    }

    /// Registers a random value for a fresh item and returns both.
    static func secret(in sandbox: Sandbox, item: String) -> String {
        let value = "ke2e-secret-" + UUID().uuidString
        sandbox.setToken(value, account: "task-\(item)")
        return value
    }

    static func sha256(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Files under the sandbox's support directory that contain `value`.
    static func files(containing value: String, in sandbox: Sandbox) -> [String] {
        let root = sandbox.supportDirectory.path
        let paths = FileManager.default.enumerator(atPath: root)?.compactMap { $0 as? String } ?? []
        return paths.filter { path in
            let data = FileManager.default.contents(atPath: root + "/" + path)
            return data?.range(of: Data(value.utf8)) != nil
        }
    }

    /// `kinhin task run NAME` as a child that can be SIGKILLed mid-run.
    static func spawnRun(_ name: String, in sandbox: Sandbox) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: E2E.kinhinBinary)
        process.arguments = ["task", "run", name]
        process.environment = sandbox.environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        return process
    }

    static func sigkill(_ process: Process) {
        guard process.isRunning else { return }
        _ = kill(process.processIdentifier, SIGKILL)
        process.waitUntilExit()
    }

    static func taskContainers() async -> Set<String> {
        let result = try? await Shell.run("container", ["list", "--all", "--quiet"], timeout: 30)
        return Set(
            (result?.trimmedStdout ?? "").split(separator: "\n").map(String.init)
                .filter { $0.hasPrefix("kinhintask-") })
    }
}

extension Infra {
    @Suite("Tasks in the sandbox", .tags(.security), .enabled(if: TaskE2E.srtAvailable))
    struct TaskSandboxTests {
        @Test("a sandboxed task reads its secret from a file, not the environment, and cannot read decoys")
        func secretsAreFilesAndDecoysAreUnreadable() async throws {
            let item = "ke2e-item-\(E2E.randomID())"
            let decoy = "ke2e-decoy-\(E2E.randomID())"
            var decoys: [URL] = []
            let sandbox = try TaskE2E.sandbox { sandbox in
                let support = sandbox.supportDirectory
                decoys = [
                    support.appendingPathComponent("decoy-in-support"),
                    support.appendingPathComponent("state/tasks/work/sibling/secrets/OTHER"),
                ]
                return TaskE2E.task(
                    "probe", runtime: "sandboxed", secrets: ["API_TOKEN": item],
                    run: """
                        s="$KINHIN_SECRETS_DIR/API_TOKEN"
                        echo "dir=$KINHIN_SECRETS_DIR"
                        echo "perms=$(stat -f %Lp "$KINHIN_SECRETS_DIR")/$(stat -f %Lp "$s")"
                        echo "sha=$(shasum -a 256 "$s" | cut -d' ' -f1)"
                        echo "value=$(cat "$s")"
                        if env | grep -qF "$(cat "$s")"; then echo env=LEAKED; else echo env=clean; fi
                        for f in '\(decoys[0].path)' '\(decoys[1].path)'; do
                          if cat "$f" 2>/dev/null; then echo; echo read=LEAKED; else echo read=denied; fi
                        done
                        """)
            }
            defer { sandbox.dispose() }
            let value = TaskE2E.secret(in: sandbox, item: item)
            for url in decoys {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(decoy.utf8).write(to: url)
            }

            let result = try await sandbox.kinhin(["task", "run", "probe"], timeout: 180)
            #expect(result.ok, "\(result.output)\n\(sandbox.log())")
            let lines = result.stdout.split(separator: "\n").map(String.init)
            #expect(lines.contains("perms=700/600"), "\(result.output)")
            #expect(lines.contains("sha=\(TaskE2E.sha256(value))"), "\(result.output)")
            #expect(lines.contains("env=clean"), "\(result.output)")
            #expect(lines.filter { $0 == "read=denied" }.count == 2, "\(result.output)")
            #expect(!result.output.contains(decoy), "a decoy was read: \(result.output)")

            let directory = try #require(lines.first { $0.hasPrefix("dir=") }).dropFirst(4)
            #expect(directory.hasSuffix("/secrets"), "\(result.output)")
            #expect(!FileManager.default.fileExists(atPath: String(directory)), "the secret files were left behind")
            let logs = try await sandbox.kinhin(["task", "logs", "probe"])
            #expect(logs.ok && !logs.output.contains(value), "the stored log holds the secret: \(logs.output)")
            #expect(!result.output.contains(value), "the streamed output holds the secret")
            #expect(TaskE2E.files(containing: value, in: sandbox) == [], "the secret is on disk after the run")
        }

        @Test("secret files a killed kinhin left behind are removed by the next run")
        func killedRunSecretsAreSwept() async throws {
            let item = "ke2e-item-\(E2E.randomID())"
            let sandbox = try TaskE2E.sandbox { _ in
                [
                    TaskE2E.task(
                        "hang", runtime: "sandboxed", secrets: ["API_TOKEN": item], run: "touch started\nsleep 60"),
                    TaskE2E.task("noop", runtime: "sandboxed", run: "true"),
                ].joined(separator: "\n")
            }
            let value = TaskE2E.secret(in: sandbox, item: item)
            let process = try TaskE2E.spawnRun("hang", in: sandbox)
            let work = sandbox.supportDirectory.appendingPathComponent("state/tasks/work")
            do {
                try await eventually("the task to start", timeout: 90, interval: 1) {
                    let runs = (try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? []
                    return runs.contains {
                        FileManager.default.fileExists(atPath: work.appendingPathComponent("\($0)/work/started").path)
                    } ? true : nil
                }
                TaskE2E.sigkill(process)
                #expect(TaskE2E.files(containing: value, in: sandbox).count == 1, "expected the orphaned secret")

                let next = try await sandbox.kinhin(["task", "run", "noop"], timeout: 120)
                #expect(next.ok, "\(next.output)")
                #expect(TaskE2E.files(containing: value, in: sandbox) == [], "the orphaned secret was not swept")
            } catch {
                TaskE2E.sigkill(process)
                _ = try? await Shell.run("pkill", ["-f", sandbox.supportDirectory.lastPathComponent], timeout: 30)
                sandbox.dispose()
                throw error
            }
            // The killed kinhin's `srt` and its script outlive it: their command lines name this sandbox.
            _ = try? await Shell.run("pkill", ["-f", sandbox.supportDirectory.lastPathComponent], timeout: 30)
            sandbox.dispose()
        }
    }

    @Suite("Tasks in an Apple container", .tags(.security), .enabled(if: TaskE2E.containerReady))
    struct TaskContainerTests {
        @Test("a container task reads its secret from a file, sees nothing of this Mac, and is deleted")
        func runsInAFreshContainer() async throws {
            let item = "ke2e-item-\(E2E.randomID())"
            let sandbox = try TaskE2E.sandbox { sandbox in
                TaskE2E.task(
                    "probe", runtime: "container", secrets: ["API_TOKEN": item],
                    run: """
                        s="$KINHIN_SECRETS_DIR/API_TOKEN"
                        echo "kernel=$(uname -s)"
                        echo "perms=$(stat -c %a "$KINHIN_SECRETS_DIR")/$(stat -c %a "$s")"
                        echo "sha=$(sha256sum "$s" | cut -d' ' -f1)"
                        if env | grep -qF "$(cat "$s")"; then echo env=LEAKED; else echo env=clean; fi
                        if [ -e '\(sandbox.configURL.path)' ] || [ -e /Users ]; then echo host=LEAKED; else echo host=absent; fi
                        """)
            }
            defer { sandbox.dispose() }
            let value = TaskE2E.secret(in: sandbox, item: item)
            let before = await TaskE2E.taskContainers()

            let result = try await sandbox.kinhin(["task", "run", "probe"], timeout: 300)
            #expect(result.ok, "\(result.output)\n\(sandbox.log())")
            for line in ["kernel=Linux", "perms=700/600", "sha=\(TaskE2E.sha256(value))", "env=clean", "host=absent"] {
                #expect(result.stdout.contains(line), "missing \(line): \(result.output)")
            }
            let left = await TaskE2E.taskContainers().subtracting(before)
            #expect(left == [], "the task's container was not deleted")
            #expect(TaskE2E.files(containing: value, in: sandbox) == [], "the secret is on this Mac after the run")
        }

        @Test(
            "the container of a killed kinhin is swept by the next run or the daemon",
            arguments: ["run", "daemon"])
        func killedRunContainerIsSwept(by sweeper: String) async throws {
            let sandbox = try TaskE2E.sandbox { _ in
                [
                    TaskE2E.task("hang", runtime: "container", run: "sleep 240"),
                    TaskE2E.task("noop", runtime: "container", run: "true"),
                ].joined(separator: "\n")
            }
            let before = await TaskE2E.taskContainers()
            var process: Process?
            var failure: Error?
            do {
                let child = try TaskE2E.spawnRun("hang", in: sandbox)
                process = child
                let mine = try await eventually("the task's container", timeout: 180, interval: 2) {
                    let new = await TaskE2E.taskContainers().subtracting(before)
                    return new.isEmpty ? nil : new
                }
                TaskE2E.sigkill(child)
                #expect(await mine.isSubset(of: TaskE2E.taskContainers()), "the container should outlive kinhin")

                if sweeper == "run" {
                    let next = try await sandbox.kinhin(["task", "run", "noop"], timeout: 300)
                    #expect(next.ok, "\(next.output)")
                } else {
                    _ = try await sandbox.startDaemon()
                }
                try await eventually("\(mine) to be swept", timeout: 90, interval: 2) {
                    await TaskE2E.taskContainers().isDisjoint(with: mine) ? true : nil
                }
            } catch {
                failure = error
            }
            if let process { TaskE2E.sigkill(process) }
            for name in await TaskE2E.taskContainers().subtracting(before) {
                _ = try? await Shell.run("container", ["delete", "--force", name], timeout: 60)
            }
            sandbox.dispose()
            if let failure { throw failure }
        }
    }
}
