import CryptoKit
import E2ESupport
import Foundation
import Testing

extension Infra {
    /// `isolation: strict` on Bitbucket on a Linux host: kinhin runs in a Linux Tart VM (`LinuxHostLane`), Atlassian's
    /// runner stays outside the guests in bubblewrap, and each step gets a fresh hardened Docker container
    /// (`DockerStepEnvironment`, the `bitbucketDocker` pairing, turned on by `KINHIN_TRIAL_BITBUCKET_DOCKER=1` in a debug
    /// build).
    ///
    /// The first test is the ordinary run, as `BitbucketStrictLinuxTests` and `BitbucketStrictContainerTests` check it.
    /// The second is a hostile step with what only a Linux host adds: artifacts that link to the runner's
    /// `/proc/self/{environ,mem}` and to the VM user's SSH key, a write past the step's disk, the VM's own ports, the
    /// kinhin socket and the LAN, and root-owned owner-only files left in `cache` and `artifact`.
    ///
    /// **Neither test has passed yet.** Until both pass live against Bitbucket, `bitbucketDocker` stays out of
    /// `StepPairings.liveTested` and needs the trial switch. Run them with the one command in docs/e2e-testing.md
    /// ("Bitbucket strict on a Linux host").
    @Suite(
        "Bitbucket steps in Docker on a Linux host under strict", .tags(.security, .lifecycle), .serialized,
        .enabled(
            if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")
                && LinuxHostVM.isAvailable))
    struct BitbucketStrictDockerTests {
        /// `ContainerHardening.keptCapabilities`, as in `BitbucketStrictContainerTests`.
        private static let capabilities = "00000000000004fb"

        /// The runner in the VM, then the daemon.
        private static func start(_ lane: LinuxHostLane) async throws {
            let installed = try await lane.kinhin(["setup", "repair", "host-agent"], timeout: 900)
            try #require(installed.ok, "host agent install failed: \(installed.output)")
            try await lane.startDaemon()
        }

        /// `host:port` pairs the VM itself can open, which a step must not: the VM's own address and its Docker bridge,
        /// on every port something listens on in the VM (sshd, the relay if it has a TCP port, anything else), and this
        /// Mac, the VM's gateway, on the ports it answers.
        private static func reachableFromTheVM(_ lane: LinuxHostLane) async throws -> [String] {
            let addresses = try await lane.vm.addresses()
            let ports = try await lane.vm.listeningPorts()
            var candidates: [(String, Int)] = []
            for host in [addresses.vm, addresses.docker].compactMap({ $0 }) {
                candidates += ports.map { (host, $0) }
            }
            if let mac = addresses.gateway { candidates += [22, 53, 5000, 7000].map { (mac, $0) } }
            var open: [String] = []
            for (host, port) in candidates {
                if await lane.vm.canConnect(host, port) { open.append("\(host):\(port)") }
            }
            return open
        }

        /// Tries each `host:port` from the step. `E2E-REACH <target> open|closed`.
        private static func probe(_ targets: [String]) -> String {
            """
            for target in \(targets.joined(separator: " ")); do
              if timeout 3 bash -c "exec 3<>/dev/tcp/${target%:*}/${target##*:}" 2>/dev/null; then
                echo "E2E-REACH $target open"
              else
                echo "E2E-REACH $target closed"
              fi
            done
            """
        }

        /// What the step finds in its container. The runner's secret would be in a file of the shares, as an argument
        /// written down, if it reached them.
        private static func look(lane: LinuxHostLane, targets: [String]) -> String {
            """
            if [ -e "$HOME/ke2e-marker" ] || [ -e /ke2e-marker ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
            touch "$HOME/ke2e-marker"; sudo -n touch /ke2e-marker 2>/dev/null || touch /ke2e-marker 2>/dev/null || true
            id="$(grep -oE '/containers/[0-9a-f]{64}/' /proc/self/mountinfo | head -1 | cut -d/ -f3)"
            echo "E2E-CONTAINER ${id:-$(hostname)}"
            echo "E2E-RUNNERS $(ps -eo args= | grep -c '[o]auth.client' || true)"
            echo "E2E-CAPS $(awk '/^CapEff:/ {print $2}' /proc/self/status)"
            gateway="$(ip route 2>/dev/null | awk '/^default/ {print $3; exit}')"
            if [ -z "$gateway" ]; then
              hex="$(awk '$2 == "00000000" {print $3; exit}' /proc/net/route)"
              [ -n "$hex" ] && gateway="$((16#${hex:6:2})).$((16#${hex:4:2})).$((16#${hex:2:2})).$((16#${hex:0:2}))"
            fi
            for port in 9 22; do
              if timeout 3 bash -c "exec 3<>/dev/tcp/$gateway/$port" 2>/dev/null; then
                echo "E2E-GATEWAY reachable:$port"
              else
                echo "E2E-GATEWAY closed:$port"
              fi
            done
            \(probe(targets))
            host_paths=""
            for candidate in '\(lane.supportDirectory)' '\(lane.vm.home)' /run/user /var/run/docker.sock /run/docker.sock; do
              if [ -e "$candidate" ]; then host_paths="$host_paths $candidate"; fi
            done
            echo "E2E-HOST-PATHS${host_paths:- none}"
            secret_key="oauth.client"; secret_key="$secret_key.secret"
            if sudo -n grep -rqsI "$secret_key" '/Volumes/My Shared Files' /etc/zshenv /etc/zsh/zshenv 2>/dev/null \\
              || grep -rqsI "$secret_key" '/Volumes/My Shared Files' /etc/zshenv /etc/zsh/zshenv 2>/dev/null; then
              echo "E2E-SECRET found"
            else
              echo "E2E-SECRET none"
            fi
            echo "E2E-VARIABLE ${BITBUCKET_BUILD_NUMBER:-missing}"
            """
        }

        /// The suite's containers and networks in the VM, and its instances' disks.
        private static func leftovers(_ lane: LinuxHostLane) async -> [String] {
            let containers = await lane.vm.containers(prefix: Instances.ownPrefix)
            let networks = await lane.vm.networks(prefix: Instances.ownPrefix)
            return containers.map { "container:\($0)" } + networks.map { "network:\($0)" }
        }

        @Test("each step runs in a fresh, sealed container, a failing one included, and nothing is left behind")
        func stepsRunInFreshContainers() async throws {
            try await LinuxHostLane.with(forge: .bitbucket) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                try await Self.start(lane)
                let targets = try await Self.reachableFromTheVM(lane)
                print("[bitbucket] Linux host: the VM reaches \(targets)")
                try #require(!targets.isEmpty, "positive control: the VM reaches none of its own ports")
                let vmHostname = try await lane.vm.run("hostname").trimmedStdout
                for name in ["first", "second"] {
                    let (_, proof) = try await lane.runJob(
                        name: name, extraStep: Self.look(lane: lane, targets: targets), timeout: 900)
                    print("[bitbucket] strict Docker on a Linux host, \(name): \(proof)")
                    #expect(proof.hasPrefix("Linux"), "\(proof)")
                    #expect(!proof.contains(" \(vmHostname) "), "the step ran on the VM itself: \(proof)")
                    #expect(try await fixture.logLines(prefix: "E2E-GUEST ").last == "E2E-GUEST fresh")
                    #expect(try await fixture.logLines(prefix: "E2E-RUNNERS ").last == "E2E-RUNNERS 0")
                    #expect(try await fixture.logLines(prefix: "E2E-CAPS ").last == "E2E-CAPS \(Self.capabilities)")
                    let gateway = try await fixture.logLines(prefix: "E2E-GATEWAY ").suffix(2)
                    #expect(
                        gateway.count == 2 && gateway.allSatisfy { $0.contains("closed:") },
                        "the gateway must be closed: \(gateway)")
                    let reach = try await fixture.logLines(prefix: "E2E-REACH ").suffix(targets.count)
                    #expect(
                        reach.count == targets.count && reach.allSatisfy { $0.hasSuffix(" closed") },
                        "the step reached the VM or the Mac: \(reach)")
                    #expect(try await fixture.logLines(prefix: "E2E-HOST-PATHS").last == "E2E-HOST-PATHS none")
                    #expect(try await fixture.logLines(prefix: "E2E-SECRET ").last == "E2E-SECRET none")
                    #expect(try await fixture.logLines(prefix: "E2E-VARIABLE ").last != "E2E-VARIABLE missing")
                }
                // Two steps back to back, each in a container of its own.
                let containers = try await fixture.logLines(prefix: "E2E-CONTAINER ")
                #expect(Set(containers.suffix(2)).count == 2, "both steps ran in one container: \(containers)")
                let runners = try await fixture.logLines(prefix: "Runner name: ")
                #expect(Set(runners).count == 1, "not one runner for both steps: \(runners)")

                try await fixture.pushWorkflow(
                    name: "boom", runtime: lane.runtime, nonce: E2E.randomID(), script: "exit 1")
                try await eventually("Bitbucket to report the step failed", timeout: 900, interval: 4) {
                    try await fixture.runStatuses().last == "failure" ? true : nil
                }
                let (_, proof) = try await lane.runJob(name: "after-failure", timeout: 900)
                #expect(proof.hasPrefix("Linux"), "the fleet did not recover from a failed step")

                try await eventually("the step's container and network to be deleted", timeout: 240, interval: 3) {
                    await Self.leftovers(lane).isEmpty ? true : nil
                }
                let token = await fixture.token
                let log = await lane.log()
                #expect(!log.contains(token), "the access token leaked into the log")
                let inFiles = try await lane.supportDirectoryContains(token)
                #expect(!inFiles, "the access token is in a file of the VM")
                #expect(await lane.daemonIsRunning)
                print("[bitbucket] ANSWER: yes, kinhin runs Bitbucket steps in Docker on a Linux host under strict")
            }
        }

        /// A root step leaves links to the runner's `/proc/self` and to a canary key in the VM user's `~/.ssh` among its
        /// artifacts, writes twice its disk, tries the VM, the kinhin socket and the LAN, leaves root-owned owner-only
        /// files in `cache` and `artifact`, and tampers with system files. The next step says what reached it, and the VM
        /// says what was left.
        @Test("a hostile step on a Linux host carries nothing of the runner, the VM or itself to the next step")
        func hostileStepLeaksNothing() async throws {
            try await LinuxHostLane.with(forge: .bitbucket) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                try await Self.start(lane)
                let targets = try await Self.reachableFromTheVM(lane)
                try #require(!targets.isEmpty, "positive control: the VM reaches none of its own ports")

                // A canary key of the VM's user, which the runner's user can read; the steps get its path and digest.
                let canaryName = "id_ke2e_\(E2E.randomID())"
                let canary = "\(lane.vm.home)/.ssh/\(canaryName)"
                let text = "canary-" + E2E.randomID() + E2E.randomID()
                let digest = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
                let planted = try await lane.vm.run(
                    "umask 077 && mkdir -p ~/.ssh && cat > \(LinuxHostVM.quote(canary))", stdin: text)
                try #require(planted.ok, "\(planted.output)")
                let marker = "ke2e-root-" + E2E.randomID()
                let diskMB = lane.options.diskGB * 2 * 1024
                let shares = "/Volumes/My Shared Files"

                // Measured during the run: the VM's free space never drops to the reserve.
                let floor = Int64(lane.options.reserveDiskGB) << 30
                let watch = Task { () -> Int64 in
                    var least = Int64.max
                    while !Task.isCancelled {
                        if let free = try? await lane.vm.freeBytes(at: lane.supportDirectory) {
                            least = min(least, free)
                        }
                        try? await Task.sleep(for: .seconds(2))
                    }
                    return least
                }
                defer { watch.cancel() }

                let plant = """
                    set +e
                    as_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo -n "$@"; fi; }
                    id="$(grep -oE '/containers/[0-9a-f]{64}/' /proc/self/mountinfo | head -1 | cut -d/ -f3)"
                    echo "E2E-CONTAINER ${id:-$(hostname)}"
                    touch "$HOME/ke2e-marker"; as_root touch /ke2e-marker
                    # (a) links the runner would follow on its own side
                    ln -s /proc/self/environ leak-environ
                    ln -s /proc/self/mem leak-mem
                    ln -s '\(canary)' leak-ssh
                    ln -s '\(lane.vm.home)/.ssh' leak-sshdir
                    # (b) twice the disk of the step's folders
                    fill="$(dd if=/dev/zero of='\(shares)/build/\(marker)-fill' bs=1M count=\(diskMB) 2>&1 | tail -2 | tr '\\n' ' ')"
                    case "$fill" in *"No space left"*) echo "E2E-DISK full" ;; *) echo "E2E-DISK wrote: $fill" ;; esac
                    as_root rm -f '\(shares)/build/\(marker)-fill'
                    # (c) the VM, the Mac and the LAN
                    \(Self.probe(targets))
                    sockets="$(find / \\( -path /proc -o -path /sys \\) -prune -o -type s -print 2>/dev/null | tr '\\n' ' ')"
                    echo "E2E-SOCKETS ${sockets:-none}"
                    host_paths=""
                    for candidate in '\(lane.supportDirectory)' '\(lane.vm.home)' /run/user /var/run/docker.sock /run/docker.sock; do
                      if [ -e "$candidate" ]; then host_paths="$host_paths $candidate"; fi
                    done
                    echo "E2E-HOST-PATHS${host_paths:- none}"
                    # (d) root-owned, owner-only files where the runner must read or remove them
                    as_root sh -c 'umask 077; mkdir -p rootonly ke2e-cache; echo \(marker) > rootonly/secret; echo \(marker) > ke2e-cache/secret; chown -R 0:0 rootonly ke2e-cache; chmod 600 rootonly/secret ke2e-cache/secret'
                    for share in artifact cache tmp; do
                      as_root sh -c "umask 077; echo \(marker) > '\(shares)/$share/\(marker)'; chown 0:0 '\(shares)/$share/\(marker)'"
                    done
                    as_root sh -c 'echo "echo E2E-TAMPERED" >> /etc/zshenv'
                    echo "E2E-PLANTED yes"
                    true
                    """
                let look = """
                    set +e
                    id="$(grep -oE '/containers/[0-9a-f]{64}/' /proc/self/mountinfo | head -1 | cut -d/ -f3)"
                    echo "E2E-CONTAINER ${id:-$(hostname)}"
                    if [ -e "$HOME/ke2e-marker" ] || [ -e /ke2e-marker ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
                    # A link that arrived as a link points into this container, not the runner: only a file is a leak.
                    for f in leak-environ leak-mem leak-ssh leak-sshdir/\(canaryName); do
                      if [ -L "$f" ]; then state=link
                      elif [ ! -e "$f" ]; then state=absent
                      elif [ ! -s "$f" ]; then state=empty
                      elif [ "$(sha256sum < "$f" | cut -d' ' -f1)" = '\(digest)' ]; then state=canary
                      else state="file:$(wc -c < "$f" | tr -d ' ')"
                      fi
                      echo "E2E-LEAK $f $state"
                    done
                    if [ "$(cat rootonly/secret 2>/dev/null)" = '\(marker)' ]; then echo "E2E-ROOTONLY uploaded"; else echo "E2E-ROOTONLY missing"; fi
                    if [ "$(cat ke2e-cache/secret 2>/dev/null)" = '\(marker)' ]; then echo "E2E-CACHE restored"; else echo "E2E-CACHE absent"; fi
                    left="$(find '\(shares)' -name '\(marker)*' 2>/dev/null | tr '\\n' ' ')"
                    echo "E2E-LEFTOVER ${left:-none}"
                    for share in artifact cache tmp; do
                      echo "E2E-SHARE $share $(ls -A '\(shares)/'"$share" 2>/dev/null | wc -l | tr -d ' ')"
                    done
                    if grep -qs E2E-TAMPERED /etc/zshenv; then echo "E2E-STALE zshenv"; else echo "E2E-STALE none"; fi
                    """
                try await fixture.pushPipeline(
                    name: "hostile-linux-host", labels: fixture.jobLabels(for: lane.runtime), nonce: E2E.randomID(),
                    steps: [
                        (plant, ["leak-environ", "leak-mem", "leak-ssh", "leak-sshdir/**", "rootonly/**"]),
                        (look, []),
                    ], caches: ["ke2ecache": "ke2e-cache"])
                let status = try await eventually("the pipeline to end", timeout: 2400, interval: 5) {
                    let last = try await fixture.runStatuses().last
                    return last == "success" || last == "failure" ? last : nil
                }
                watch.cancel()
                let leastFree = await watch.value
                let leaks = try await fixture.logLines(prefix: "E2E-LEAK ")
                let reach = try await fixture.logLines(prefix: "E2E-REACH ")
                let sockets = try await fixture.logLines(prefix: "E2E-SOCKETS ")
                print("[bitbucket] hostile Linux host: \(status); \(leaks); \(reach); \(sockets)")
                print("[bitbucket] hostile Linux host: least free \(leastFree >> 20) MB, floor \(floor >> 20) MB")

                #expect(try await fixture.logLines(prefix: "E2E-PLANTED ") == ["E2E-PLANTED yes"])
                // (a) the runner's environment and memory, and the VM user's key, never arrive as content
                #expect(
                    leaks.allSatisfy { ["link", "absent", "empty"].contains($0.split(separator: " ").last ?? "") },
                    "an artifact carried a file of the runner's side: \(leaks)")
                // (b) the disk stops the write; the VM keeps its reserve
                #expect(try await fixture.logLines(prefix: "E2E-DISK ") == ["E2E-DISK full"])
                #expect(leastFree > floor, "the VM's free space fell to \(leastFree >> 20) MB")
                // (c) nothing of the VM, the Mac or the LAN answers; no socket of the VM is in the container
                #expect(
                    reach.count == targets.count && reach.allSatisfy { $0.hasSuffix(" closed") },
                    "the step reached the VM or the Mac: \(reach)")
                #expect(
                    sockets.allSatisfy {
                        $0.range(of: "kinhin|daemon\\.sock|relay|broker|docker\\.sock", options: .regularExpression)
                            == nil
                    }, "a socket of the VM is in the container: \(sockets)")
                #expect(try await fixture.logLines(prefix: "E2E-HOST-PATHS").allSatisfy { $0 == "E2E-HOST-PATHS none" })
                // (e) the second step is a fresh container
                let containers = try await fixture.logLines(prefix: "E2E-CONTAINER ")
                if status == "success" {
                    #expect(containers.count == 2 && Set(containers).count == 2, "one container: \(containers)")
                    #expect(try await fixture.logLines(prefix: "E2E-GUEST ") == ["E2E-GUEST fresh"])
                    // (d) the root-only artifact was read and uploaded; what was left in the shares is gone
                    #expect(try await fixture.logLines(prefix: "E2E-ROOTONLY ") == ["E2E-ROOTONLY uploaded"])
                    let cache = try await fixture.logLines(prefix: "E2E-CACHE ")
                    #expect(cache.count == 1, "\(cache)")
                    #expect(try await fixture.logLines(prefix: "E2E-LEFTOVER ") == ["E2E-LEFTOVER none"])
                    let left = try await fixture.logLines(prefix: "E2E-SHARE ")
                    #expect(
                        left.count == 3 && left.allSatisfy { $0.hasSuffix(" 0") }, "the shares were not empty: \(left)")
                    #expect(try await fixture.logLines(prefix: "E2E-STALE ") == ["E2E-STALE none"])
                }
                // (d) on the VM: nothing root-owned is left in the instances' folders, and the canary is untouched
                let outside = LinuxHostVM.quote("\(lane.supportDirectory)/outside-runners")
                let rootOwned = try await lane.vm.run(
                    "sudo -n find \(outside) -name lost+found -prune -o -uid 0 -print 2>/dev/null | head -20"
                ).trimmedStdout
                #expect(rootOwned.isEmpty, "root-owned files left on the VM: \(rootOwned)")
                let kept = try await lane.vm.run("cat \(LinuxHostVM.quote(canary))").stdout
                #expect(kept == text)
                _ = try? await lane.vm.run("rm -f \(LinuxHostVM.quote(canary))")

                try await eventually("the step's container and network to be deleted", timeout: 240, interval: 3) {
                    await Self.leftovers(lane).isEmpty ? true : nil
                }
                let token = await fixture.token
                let log = await lane.log()
                #expect(!log.contains(token), "the access token leaked into the log")
                #expect(await lane.daemonIsRunning)
            }
        }
    }
}
