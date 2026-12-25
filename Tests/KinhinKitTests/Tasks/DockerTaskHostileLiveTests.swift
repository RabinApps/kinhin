import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `runtime: docker` tasks, live: hostile task scripts run through the real executor in real Docker containers. Skipped
/// unless `KINHIN_HOSTILE_DOCKER_IMAGE` names a local image with bash and perl. On a Mac the attacks are on Docker's
/// Linux VM; on a Linux host they are on this machine's own kernel and network.
final class DockerTaskHostileLiveTests: XCTestCase {
    private var directories: [URL] = []

    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_DOCKER_IMAGE"])
    }

    override func tearDown() async throws {
        TestSandbox.forbidRealRuntimes()
        for directory in directories { try? FileManager.default.removeItem(at: directory) }  // temp files
    }

    private func image() async throws -> (reference: String, platform: LinuxPlatform) {
        guard let image = ProcessInfo.processInfo.environment["KINHIN_HOSTILE_DOCKER_IMAGE"] else {
            throw XCTSkip("set KINHIN_HOSTILE_DOCKER_IMAGE to a local image with bash and perl")
        }
        let architecture = await DockerRuntime(shell: Shell(), image: image).imageArchitecture(of: image)
        let platform = LinuxPlatform.allCases.first { $0.dockerArchitecture == architecture }
        return (image, try XCTUnwrap(platform, "\(image) is not local"))
    }

    private func temporaryDirectory() -> URL {
        let directory = TaskTestDates.temporaryDirectory()
        directories.append(directory)
        return directory
    }

    private func executor(platform: LinuxPlatform, ledger: URL) -> VMTaskExecutor {
        var config = makeTestConfig()
        config.docker = .init(image: "unused", cpus: 1, memoryGB: 1, platform: platform)
        config.maxRunners = 4
        let fixed = config
        var environment = VMTaskExecutor.Environment.live(shell: Shell())
        environment.config = { fixed }
        environment.host = { HostResources(logicalCores: 64, memoryGB: 256, freeDiskGB: 2_000, arm64: true) }
        environment.slots = TaskInstanceSlots(ledger: InstanceLedger(directory: ledger))
        return VMTaskExecutor(environment: environment)
    }

    /// `strict` where the host allows it, so a Linux host is attacked in the mode it runs by default.
    private func task(_ run: String, image: String) -> TaskDefinition {
        TaskDefinition(
            name: "hostile", run: run, runtime: .docker, image: image,
            isolation: HostPlatform.hasMacRuntimes ? .shared : .strict)
    }

    private func request(
        _ task: TaskDefinition, environment: [String: String] = [:], secrets: [String: String] = [:]
    ) -> TaskExecutionRequest {
        let run = "hostile-" + UUID().uuidString.prefix(8).lowercased()
        return TaskExecutionRequest(
            task: task, runID: run, attempt: 1, environment: environment, secrets: secrets)
    }

    private func name(of request: TaskExecutionRequest) -> String {
        "\(VMTaskExecutor.namePrefix)\(request.runID)-\(request.attempt)"
    }

    private func docker(_ arguments: String...) async throws -> ShellResult {
        try await Shell().run([DockerRuntime.resolvedBinaryPath] + arguments, cwd: nil, timeout: 60)
    }

    private func output(of execution: any TaskExecution) async throws -> String {
        var text = ""
        for await chunk in execution.output { text += chunk }
        _ = try await execution.wait()
        return text
    }

    func testATaskReachesNeitherTheKernelTheHostNorItsNetwork() async throws {
        let (image, platform) = try await image()
        let request = request(
            task(
                KernelEscapeAttacks.containerScript + #"""

                    for s in /var/run/docker.sock /run/docker.sock /run/containerd/containerd.sock; do
                      [ -e "$s" ] && echo "LEAK:socket-$s"
                    done
                    for d in /Users /host_mnt /opt/kinhin-cache /var/kinhin-cache; do [ -e "$d" ] && echo "LEAK:host-$d"; done
                    mount -t tmpfs none /mnt 2>/dev/null && echo LEAK:mount
                    unshare -r true 2>/dev/null && echo note:user-namespaces
                    echo x > /proc/sys/kernel/core_pattern 2>/dev/null && echo LEAK:core-pattern
                    grep -q 'NoNewPrivs:.1' /proc/self/status && echo CONTROL:no-new-privs
                    hop="$(perl -ne '@f = split; print join ".", reverse map { hex } $f[2] =~ /../g if $f[1] eq "00000000"' /proc/net/route)"
                    for a in "$hop" 169.254.169.254 192.168.65.254 10.0.0.1; do
                      answer="$(timeout 5 bash -c "exec 3<>/dev/tcp/$a/80" 2>&1)" && echo "LEAK:reached-$a"
                      case $answer in *"No route to host"*) echo "CONTROL:blocked-$a" ;; *) echo "LEAK:unfiltered-$a $answer" ;; esac
                    done
                    """#, image: image))
        let execution = try await executor(platform: platform, ledger: temporaryDirectory()).start(request)
        let output: String
        do { output = try await self.output(of: execution) } catch {
            try await execution.destroy()
            throw error
        }
        try await execution.destroy()
        XCTAssertFalse(output.contains("LEAK:"), output)
        let controls = KernelEscapeAttacks.containerControls + ["no-new-privs", "blocked-169.254.169.254"]
        for control in controls {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "\(control) missing\n\(output)")
        }
        let left = try await docker("ps", "--all", "--format", "{{.Names}}")
        XCTAssertTrue(left.succeeded)
        XCTAssertFalse(left.stdout.contains(name(of: request)), "the container outlived its run")
    }

    /// Two tasks at once: one holds secrets and listens, the other looks for both. The secrets must not be in what
    /// Docker tells any of its users either.
    func testATaskCannotReachAnothersSecretsOrPorts() async throws {
        let (image, platform) = try await image()
        let executor = executor(platform: platform, ledger: temporaryDirectory())
        let secret = "DECOY-" + UUID().uuidString
        let victimRequest = request(
            task(
                #"""
                grep -q DECOY "$KINHIN_SECRETS_DIR/TOKEN" && echo CONTROL:secret-readable
                perl -MIO::Socket::INET -e '$| = 1;
                  my $s = IO::Socket::INET->new(Listen => 5, LocalPort => 47123, ReuseAddr => 1) or die;
                  print "listening\n"; while (my $c = $s->accept) { print $c "DECOY-PORT\n" }' &
                sleep 120
                """#, image: image), environment: ["PLAIN": secret], secrets: ["TOKEN": secret])
        let victim = try await executor.start(victimRequest)
        do {
            var seen = ""
            for await chunk in victim.output {
                seen += chunk
                if seen.contains("listening") { break }
            }
            XCTAssertTrue(seen.contains("CONTROL:secret-readable"), seen)
            let id = name(of: victimRequest)
            let own = try await docker("exec", id, "bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/47123; head -1 <&3")
            XCTAssertTrue(own.stdout.contains("DECOY-PORT"), "positive control: \(own)")
            let inspected = try await docker("inspect", id)
            XCTAssertTrue(inspected.stdout.contains(id), "positive control")
            XCTAssertFalse(inspected.stdout.contains(secret), "docker inspect shows the secret")
            let logs = try await docker("logs", id)
            XCTAssertFalse((logs.stdout + logs.stderr).contains(secret), "docker logs shows the secret")
            let address = try await docker(
                "inspect", "--format", "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}", id
            ).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            XCTAssertFalse(address.isEmpty)

            let attacker = try await executor.start(
                request(
                    task(
                        """
                        echo ATTACK-RAN
                        cat /proc/[0-9]*/environ /proc/[0-9]*/cmdline 2>/dev/null | tr '\\0' '\\n' | grep '\(secret)' | grep -v grep
                        find / -xdev -name TOKEN 2>/dev/null
                        timeout 5 bash -c 'exec 3<>/dev/tcp/\(address)/47123; head -1 <&3' 2>&1
                        ls /dev/shm /tmp
                        """, image: image)))
            let output = try await self.output(of: attacker)
            try await attacker.destroy()
            XCTAssertTrue(output.contains("ATTACK-RAN"), output)
            XCTAssertFalse(output.contains("DECOY-PORT"), output)
            XCTAssertFalse(output.contains("kinhin-secrets/TOKEN"), output)
            XCTAssertTrue(output.contains("No route to host"), output)
        } catch {
            try await victim.destroy()
            throw error
        }
        try await victim.destroy()
    }

    /// Planted links and names must not write or read anything outside the run's artifact folder.
    func testPlantedArtifactsStayInTheirFolder() async throws {
        let (image, platform) = try await image()
        let root = temporaryDirectory()
        let destination = root.appendingPathComponent("artifacts", isDirectory: true)
        let execution = try await executor(platform: platform, ledger: temporaryDirectory()).start(
            request(
                task(
                    """
                    mkdir out && echo fine > out/ok.txt
                    ln -s /etc/passwd out/link.txt
                    ln -s / rootdir
                    echo x > 'out/$(touch pwned).txt'
                    """, image: image)))
        do {
            _ = try await output(of: execution)
            let copied = try await execution.collectArtifacts(matching: ["*.txt"], into: destination)
            XCTAssertEqual(copied, ["out/$(touch pwned).txt", "out/ok.txt"])
        } catch {
            try await execution.destroy()
            throw error
        }
        try await execution.destroy()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["artifacts"])
    }

    /// A cancelled run and one whose process died both leave no container, and the sweep touches nothing else.
    func testCancelledAndOrphanedRunsLeaveNoContainer() async throws {
        let (image, platform) = try await image()
        let directory = temporaryDirectory()
        let executor = executor(platform: platform, ledger: directory)
        let cancelled = request(task("sleep 300", image: image))
        let execution = try await executor.start(cancelled)
        await execution.cancel()
        try await execution.destroy()

        let orphan = request(task("true", image: image))
        let bystander = "kinhintask-unrecorded-\(UUID().uuidString.prefix(8).lowercased())"
        let created = try await docker("run", "--detach", "--rm", "--name", name(of: orphan), image, "sleep", "300")
        XCTAssertTrue(created.succeeded, created.stderr)
        let other = try await docker("run", "--detach", "--rm", "--name", bystander, image, "sleep", "300")
        XCTAssertTrue(other.succeeded, other.stderr)
        let dead = InstanceLedger(directory: directory)
        try dead.hold(.init(name: name(of: orphan), runtime: .docker, isMacOS: false, since: Date()))
        dead.release(name(of: orphan), keepRecord: true)
        await executor.sweepLeftovers()
        let names = try await docker("ps", "--all", "--format", "{{.Names}}").outputLines
        _ = try await docker("rm", "--force", bystander, name(of: orphan))
        XCTAssertFalse(names.contains(name(of: cancelled)))
        XCTAssertFalse(names.contains(name(of: orphan)), "the dead run's container was not swept")
        XCTAssertTrue(names.contains(bystander), "a container kinhin has no record of was removed")
    }
}
