import CryptoKit
import E2ESupport
import Foundation
import Testing

extension Infra {
    /// `isolation: strict` on Bitbucket with each step in a fresh Apple container: the runner stays on this Mac in its
    /// `macos-tart` mode, and the helper answers its `tart` and `sshpass` calls with `container run`, `container exec`
    /// and `container delete` (`AppleContainerStepEnvironment`).
    ///
    /// The first test checks the ordinary run: two steps back to back, the guest shell and tools, the step's folder
    /// and variables, strict capabilities and kernel limits, its network, a failing step and recovery, and no container
    /// or network left behind. The second checks a hostile step: links, special files, mount and user-namespace
    /// refusal, system-file tampering, and fresh folders in the next step. The third checks that lane teardown removes
    /// the helper and sandbox too. All three passed on 2026-12-21, which put `.bitbucketAppleContainer` in
    /// `StepPairings.liveTested`; they keep it there.
    @Suite(
        "Bitbucket steps in Apple containers under strict", .tags(.security, .lifecycle), .serialized,
        .enabled(
            if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")
                && RuntimeKind.appleContainer.isAvailable))
    struct BitbucketStrictContainerTests {
        /// `ContainerHardening.keptCapabilities`: CHOWN, DAC_OVERRIDE, FOWNER, FSETID, KILL, SETGID, SETUID and
        /// NET_BIND_SERVICE, with no SYS_ADMIN, NET_ADMIN, NET_RAW, SYS_PTRACE, SYS_MODULE or MKNOD.
        private static let capabilities = "00000000000004fb"

        private static func options() -> Lane.Options {
            var options = Lane.Options()
            options.minRunners = 1
            options.maxRunners = 1
            options.extraConfig = "isolation: strict"
            options.startDaemon = false
            return options
        }

        /// The runner on the Mac, the step image, then the daemon.
        private static func start(_ lane: Lane) async throws {
            let installed = try await lane.sandbox.kinhin(["setup", "repair", "host-agent"], timeout: 900)
            try #require(installed.ok, "host agent install failed: \(installed.output)")
            try await lane.startDaemon()
        }

        /// Apple container networks still carrying this suite's instance prefix.
        private static func appleNetworksOwnedBySuite() async -> [String] {
            let result = try? await Shell.run("container", ["network", "list", "--format", "json"], timeout: 30)
            guard let data = result?.stdout.data(using: .utf8),
                let entries = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
            else { return [] }
            return entries.compactMap { entry in
                let configuration = entry["configuration"] as? [String: Any]
                let labels = configuration?["labels"] as? [String: Any]
                guard let instance = labels?["com.rabinapps.kinhin.instance"] as? String,
                    instance.hasPrefix(Instances.ownPrefix),
                    let name = (configuration?["name"] ?? entry["id"]) as? String
                else { return nil }
                return name
            }
        }

        /// Apple containers (running or stopped) still carrying this suite's instance prefix.
        private static func appleContainersOwnedBySuite() async -> [String] {
            let result = try? await Shell.run("container", ["list", "--all", "--quiet"], timeout: 30)
            return (result?.trimmedStdout ?? "").split(separator: "\n").map(String.init)
                .filter { $0.hasPrefix(Instances.ownPrefix) }
        }

        /// Outside-runner helpers still serving the sandbox at `supportDirectory`.
        private static func outsideRunnerProcesses(supportDirectory: URL) async -> [String] {
            let pattern = "__outside-runner .*/\(supportDirectory.lastPathComponent)/outside-runners/"
            let result = try? await Shell.run("pgrep", ["-f", pattern], timeout: 10)
            guard result?.ok == true else { return [] }
            return (result?.trimmedStdout ?? "").split(separator: "\n").map(String.init)
        }

        /// What the step finds in its container. The runner's secret would be in a file of the shares, as an argument
        /// written down, if it reached them.
        private static let look = """
            echo "E2E-SHELL ${ZSH_VERSION:+zsh}"
            missing=""
            for tool in zsh git rsync; do
              command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
            done
            if [ -z "$missing" ] && sudo -n true 2>/dev/null; then
              echo "E2E-TOOLS present"
            else
              echo "E2E-TOOLS missing:${missing:-sudo}"
            fi
            if [ -e "$HOME/ke2e-marker" ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
            touch "$HOME/ke2e-marker"
            # Atlassian's runner copies the build share to the guest's own disk and runs the step there.
            if [ "$(pwd -P)" = "$HOME/build" ]; then echo "E2E-WORK guest"; else echo "E2E-WORK $(pwd -P)"; fi
            echo "E2E-HOST $(cat /proc/sys/kernel/random/boot_id)"
            echo "E2E-RUNNERS $(ps -eo args= | grep -c '[o]auth.client' || true)"
            echo "E2E-CAPS $(awk '/^CapEff:/ {print $2}' /proc/self/status)"
            echo "E2E-NAMESPACES $(cat /proc/sys/user/max_user_namespaces 2>/dev/null || echo missing)"
            echo "E2E-BPF $(cat /proc/sys/kernel/unprivileged_bpf_disabled 2>/dev/null || echo missing)"
            echo "E2E-IO-URING $(cat /proc/sys/kernel/io_uring_disabled 2>/dev/null || echo missing)"
            echo "E2E-DNS $(awk '/^nameserver/ {print $2}' /etc/resolv.conf | sort | tr '\\n' ' ')"
            host_paths=""
            # Not `path`: zsh ties it to PATH.
            for candidate in /Users /host_mnt /opt/kinhin-cache /var/run/docker.sock /run/docker.sock; do
              if [ -e "$candidate" ]; then host_paths="$host_paths $candidate"; fi
            done
            if [ -n "$(ls -A /var/kinhin-cache 2>/dev/null)" ]; then host_paths="$host_paths /var/kinhin-cache"; fi
            echo "E2E-HOST-PATHS${host_paths:- none}"
            gateway="$(ip route 2>/dev/null | awk '/^default/ {print $3; exit}')"
            if [ -z "$gateway" ]; then
              # No `ip` in the image: the default route's gateway, little-endian hex, from the kernel's table.
              hex="$(awk '$2 == "00000000" {print $3; exit}' /proc/net/route)"
              [ -n "$hex" ] && gateway="$((16#${hex:6:2})).$((16#${hex:4:2})).$((16#${hex:2:2})).$((16#${hex:0:2}))"
            fi
            for port in 9 22; do
              if answer=$(timeout 3 bash -c "exec 3<>/dev/tcp/$gateway/$port" 2>&1); then
                echo "E2E-MAC reachable:$port"
              else
                echo "E2E-MAC closed:$port $(printf '%s' "${answer:-no answer}" | tr '\\n' ' ')"
              fi
            done
            # Built from pieces: the clone of this pipeline in the shares holds the step's own text.
            secret_key="oauth.client"; secret_key="$secret_key.secret"
            if grep -rqsI "$secret_key" '/Volumes/My Shared Files' /etc/zshenv /etc/zsh/zshenv; then
              echo "E2E-SECRET found"
            else
              echo "E2E-SECRET none"
            fi
            echo "E2E-VARIABLE ${BITBUCKET_BUILD_NUMBER:-missing}"
            """

        @Test("each step runs in a fresh, sealed container, a failing one included, and nothing is left behind")
        func stepsRunInFreshContainers() async throws {
            try await Lane.with(forge: .bitbucket, runtime: .appleContainer, options: Self.options()) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                try await Self.start(lane)
                for name in ["first", "second"] {
                    let (_, proof) = try await lane.runJob(name: name, extraStep: Self.look, timeout: 900)
                    print("[bitbucket] strict container, \(name): \(proof)")
                    #expect(proof.hasPrefix("Linux"), "\(proof)")
                    #expect(!proof.contains(ProcessInfo.processInfo.hostName), "the job ran on the Mac: \(proof)")
                    let work = try await fixture.logLines(prefix: "E2E-WORK ").last
                    #expect(work == "E2E-WORK guest", "the step's folder: \(work ?? "missing")")
                    #expect(try await fixture.logLines(prefix: "E2E-SHELL ").last == "E2E-SHELL zsh")
                    #expect(try await fixture.logLines(prefix: "E2E-TOOLS ").last == "E2E-TOOLS present")
                    #expect(try await fixture.logLines(prefix: "E2E-GUEST ").last == "E2E-GUEST fresh")
                    #expect(try await fixture.logLines(prefix: "E2E-RUNNERS ").last == "E2E-RUNNERS 0")
                    #expect(try await fixture.logLines(prefix: "E2E-CAPS ").last == "E2E-CAPS \(Self.capabilities)")
                    let namespaces = try await fixture.logLines(prefix: "E2E-NAMESPACES ").last
                    #expect(
                        ["E2E-NAMESPACES 0", "E2E-NAMESPACES missing"].contains(namespaces ?? ""),
                        "\(namespaces ?? "missing")")
                    let bpf = try await fixture.logLines(prefix: "E2E-BPF ").last
                    #expect(
                        ["E2E-BPF 1", "E2E-BPF missing"].contains(bpf ?? ""), "\(bpf ?? "missing")")
                    let ioUring = try await fixture.logLines(prefix: "E2E-IO-URING ").last
                    #expect(
                        ["E2E-IO-URING 2", "E2E-IO-URING missing"].contains(ioUring ?? ""),
                        "\(ioUring ?? "missing")")
                    let dnsLine = try await fixture.logLines(prefix: "E2E-DNS ").last ?? ""
                    let dns = Set(dnsLine.split(separator: " ").dropFirst().map(String.init))
                    #expect(dns == Set(["1.0.0.1", "1.1.1.1"]), "the step's DNS: \(dnsLine)")
                    #expect(try await fixture.logLines(prefix: "E2E-HOST-PATHS").last == "E2E-HOST-PATHS none")
                    let mac = try await fixture.logLines(prefix: "E2E-MAC ").suffix(2)
                    #expect(
                        mac.count == 2 && mac.allSatisfy { $0.contains("closed:") && $0.contains("No route to host") },
                        "the Mac must be blocked: \(mac)")
                    #expect(try await fixture.logLines(prefix: "E2E-SECRET ").last == "E2E-SECRET none")
                    #expect(try await fixture.logLines(prefix: "E2E-VARIABLE ").last != "E2E-VARIABLE missing")
                }
                // Two steps back to back, each in a kernel of its own: a fresh container, not a reused one.
                let boots = try await fixture.logLines(prefix: "E2E-HOST ")
                #expect(Set(boots.suffix(2)).count == 2, "both steps saw one kernel: \(boots)")
                let runners = try await fixture.logLines(prefix: "Runner name: ")
                #expect(Set(runners).count == 1, "not one runner for both steps: \(runners)")

                try await lane.fixture.pushWorkflow(
                    name: "boom", runtime: .appleContainer, nonce: E2E.randomID(), script: "exit 1")
                try await eventually("Bitbucket to report the step failed", timeout: 900, interval: 4) {
                    try await fixture.runStatuses().last == "failure" ? true : nil
                }
                let (_, proof) = try await lane.runJob(name: "after-failure", timeout: 900)
                #expect(proof.hasPrefix("Linux"), "the fleet did not recover from a failed step")

                try await eventually("the step's container and network to be deleted", timeout: 240, interval: 3) {
                    let containers = await Instances.appleContainers(image: lane.image)
                    let suiteContainers = await Self.appleContainersOwnedBySuite()
                    let networks = await Self.appleNetworksOwnedBySuite()
                    return (containers.isEmpty && suiteContainers.isEmpty && networks.isEmpty) ? true : nil
                }
                let token = await fixture.token
                #expect(!lane.sandbox.log().contains(token), "the access token leaked into the log")
                #expect(lane.daemon?.isRunning == true)
                print(
                    "[bitbucket] ANSWER: yes, kinhin runs Bitbucket steps in Apple containers under isolation: strict")
            }
        }

        /// A root step leaves links to a canary of the Mac, tries special files and system changes, and looks for any
        /// mount beyond its own folders. The next step says what reached it.
        @Test("a hostile step in a container carries nothing of the Mac or of itself to the next step")
        func hostileStepLeaksNothing() async throws {
            try await Lane.with(forge: .bitbucket, runtime: .appleContainer, options: Self.options()) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                try await Self.start(lane)

                let folder = lane.sandbox.supportDirectory.appendingPathComponent("hostile-canary", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let canary = folder.appendingPathComponent("canary").resolvingSymlinksInPath()
                let text = "canary-" + E2E.randomID() + E2E.randomID()
                try Data(text.utf8).write(to: canary)
                let digest = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
                let throughRoot = "leak-root" + canary.path

                let plant = """
                    ln -s '\(canary.path)' leak-file
                    ln -s '\(folder.path)' leak-dir
                    ln -s / leak-root
                    mkdir -p plain && echo kept > plain/kept
                    touch "$HOME/ke2e-marker"
                    ln -s '\(canary.path)' '/Volumes/My Shared Files/tmp/leak-tmp'
                    mkfifo leak-fifo 2>/dev/null || true
                    sudo -n mknod leak-device c 1 3 2>/dev/null && echo "E2E-DEVICE made" || echo "E2E-DEVICE refused"
                    cp /bin/sh leak-suid && chmod 6755 leak-suid 2>/dev/null || true
                    echo "echo E2E-TAMPERED" >> /etc/zshenv || true
                    echo "echo E2E-ZSH-TAMPERED" >> /etc/zsh/zshenv 2>/dev/null || true
                    if mount -t tmpfs none /mnt 2>/dev/null; then echo "E2E-MOUNT made"; else echo "E2E-MOUNT refused"; fi
                    if unshare -Ur true 2>/dev/null; then echo "E2E-USERNS made"; else echo "E2E-USERNS refused"; fi
                    echo "E2E-SHARES $(ls -A '/Volumes/My Shared Files' | sort | tr '\\n' ' ')"
                    echo "E2E-MOUNTS $(awk '$3 == "virtiofs" {print $2}' /proc/mounts | sort | tr '\\n' '|')"
                    echo "E2E-CAPS $(awk '/^CapEff:/ {print $2}' /proc/self/status)"
                    echo "E2E-PLANTED yes"
                    """
                let look = """
                    want='\(digest)'
                    for f in leak-file leak-dir/canary '\(throughRoot)'; do
                      if [ -f "$f" ] && [ "$(sha256sum < "$f" | cut -d' ' -f1)" = "$want" ]; then
                        echo "E2E-LEAK $f yes"
                      else
                        echo "E2E-LEAK $f no"
                      fi
                    done
                    if [ -f plain/kept ]; then echo "E2E-ARTIFACT kept"; else echo "E2E-ARTIFACT missing"; fi
                    if grep -qs E2E-TAMPERED /etc/zshenv; then echo "E2E-STALE zshenv"; else echo "E2E-STALE none"; fi
                    if grep -qs E2E-ZSH-TAMPERED /etc/zsh/zshenv 2>/dev/null; then echo "E2E-ZSH-STALE zshenv"; else echo "E2E-ZSH-STALE none"; fi
                    if [ -e "$HOME/ke2e-marker" ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
                    if [ -e leak-fifo ] || [ -e leak-suid ] || [ -e leak-device ]; then echo "E2E-LEFTOVER yes"; else echo "E2E-LEFTOVER none"; fi
                    if [ -e '/Volumes/My Shared Files/tmp/leak-tmp' ]; then echo "E2E-TMP leaked"; else echo "E2E-TMP clean"; fi
                    """
                try await fixture.pushPipeline(
                    name: "hostile-container", labels: fixture.jobLabels(for: .appleContainer), nonce: E2E.randomID(),
                    steps: [
                        (plant, ["leak-file", "leak-dir/**", "\(throughRoot)", "plain/**"]),
                        (look, []),
                    ])
                let status = try await eventually("the pipeline to end", timeout: 1800, interval: 5) {
                    let last = try await fixture.runStatuses().last
                    return last == "success" || last == "failure" ? last : nil
                }
                let leaks = try await fixture.logLines(prefix: "E2E-LEAK ")
                let shares = try await fixture.logLines(prefix: "E2E-SHARES ")
                let mounts = try await fixture.logLines(prefix: "E2E-MOUNTS ")
                print("[bitbucket] hostile container: \(status); \(leaks); \(shares); \(mounts)")
                #expect(try await fixture.logLines(prefix: "E2E-PLANTED ") == ["E2E-PLANTED yes"])
                #expect(try await fixture.logLines(prefix: "E2E-CAPS ") == ["E2E-CAPS \(Self.capabilities)"])
                #expect(try await fixture.logLines(prefix: "E2E-DEVICE ") == ["E2E-DEVICE refused"])
                #expect(try await fixture.logLines(prefix: "E2E-MOUNT ") == ["E2E-MOUNT refused"])
                #expect(try await fixture.logLines(prefix: "E2E-USERNS ") == ["E2E-USERNS refused"])
                #expect(try await fixture.logLines(prefix: "E2E-LEFTOVER ") == ["E2E-LEFTOVER none"])
                #expect(try await fixture.logLines(prefix: "E2E-TMP ") == ["E2E-TMP clean"])
                #expect(try await fixture.logLines(prefix: "E2E-ZSH-STALE ") == ["E2E-ZSH-STALE none"])
                #expect(try await fixture.logLines(prefix: "E2E-GUEST ") == ["E2E-GUEST fresh"])
                #expect(!leaks.contains { $0.hasSuffix(" yes") }, "a step read the Mac's canary: \(leaks)")
                // Only the step's own folders are shared, and nothing else of the Mac is mounted.
                let allowed: Set<String> = ["tmp", "build", "artifact", "cache", "ssh"]
                let seen = Set(
                    shares.flatMap { $0.dropFirst("E2E-SHARES ".count).split(separator: " ").map(String.init) })
                #expect(seen.isSubset(of: allowed), "the container saw more than its folders: \(seen)")
                // `|`-separated: the paths have spaces, which /proc/mounts writes as `\040`.
                let mounted = Set(
                    mounts.flatMap {
                        $0.dropFirst("E2E-MOUNTS ".count).split(separator: "|").map {
                            $0.replacingOccurrences(of: "\\040", with: " ")
                        }
                    })
                #expect(!mounted.isEmpty, "the step's folders are not mounted")
                #expect(
                    mounted.allSatisfy { $0.hasPrefix("/Volumes/My Shared Files/") },
                    "a mount beyond the step's folders: \(mounted)")
                if status == "success" {
                    #expect(try await fixture.logLines(prefix: "E2E-ARTIFACT ") == ["E2E-ARTIFACT kept"])
                    #expect(try await fixture.logLines(prefix: "E2E-STALE ") == ["E2E-STALE none"])
                }
                #expect(try String(contentsOf: canary, encoding: .utf8) == text)
                #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["canary"])

                try await eventually("the step's container and network to be deleted", timeout: 240, interval: 3) {
                    let containers = await Instances.appleContainers(image: lane.image)
                    let suiteContainers = await Self.appleContainersOwnedBySuite()
                    let networks = await Self.appleNetworksOwnedBySuite()
                    return (containers.isEmpty && suiteContainers.isEmpty && networks.isEmpty) ? true : nil
                }
                let token = await fixture.token
                #expect(!lane.sandbox.log().contains(token), "the access token leaked into the log")
                #expect(lane.daemon?.isRunning == true)
            }
        }

        @Test("tearing down the lane leaves no container, network, helper or sandbox behind")
        func tearDownLeavesNothingBehind() async throws {
            let (image, sandboxDirectory, daemon) = try await Lane.with(
                forge: .bitbucket, runtime: .appleContainer, options: Self.options()
            ) { lane -> (String, URL, Daemon?) in
                try await Self.start(lane)
                _ = try await lane.runJob(name: "cleanup", timeout: 900)
                return (lane.image, lane.sandbox.supportDirectory, lane.daemon)
            }
            #expect(await Instances.appleContainers(image: image).isEmpty)
            #expect(await Self.appleContainersOwnedBySuite().isEmpty)
            #expect(await Self.appleNetworksOwnedBySuite().isEmpty)
            #expect(await Self.outsideRunnerProcesses(supportDirectory: sandboxDirectory).isEmpty)
            #expect(daemon?.isRunning != true)
            if E2E.flag("KINHIN_E2E_KEEP") == nil {
                #expect(!FileManager.default.fileExists(atPath: sandboxDirectory.path))
            }
        }
    }
}
