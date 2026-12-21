import CryptoKit
import E2ESupport
import Foundation
import Testing

extension Infra {
    /// `isolation: strict` on Bitbucket with Linux steps: the runner stays on this Mac in its `macos-tart` mode, created
    /// with the `linux.shell` label, and each step gets a fresh Linux Tart VM (`OutsideRunnerLinuxGuest`). kinhin refuses
    /// this until it has passed here, so the lane turns it on with the debug build's `KINHIN_OUTSIDE_LINUX_STEPS`.
    ///
    /// The first test is the ordinary run; the second is a hostile step. Both are the live run that has to pass before
    /// `OutsideRunner.linuxStepsLiveTested` may be set.
    @Suite(
        "Bitbucket Linux steps under strict", .tags(.security, .lifecycle), .serialized,
        .enabled(
            if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")
                && RuntimeKind.tartLinux.isAvailable))
    struct BitbucketStrictLinuxTests {
        private static func options() -> Lane.Options {
            var options = Lane.Options()
            options.minRunners = 1
            options.maxRunners = 1
            options.extraConfig = "isolation: strict"
            options.startDaemon = false
            options.environment["KINHIN_OUTSIDE_LINUX_STEPS"] = "1"
            return options
        }

        /// The runner on the Mac, then the daemon.
        private static func start(_ lane: Lane) async throws {
            let installed = try await lane.sandbox.kinhin(["setup", "repair", "host-agent"], timeout: 900)
            try #require(installed.ok, "host agent install failed: \(installed.output)")
            try await lane.startDaemon()
        }

        /// What the step finds in its guest. The runner's secret would be in a file of the shares, as an argument
        /// written down, if it reached them.
        private static let look = """
            if [ -e "$HOME/ke2e-marker" ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
            touch "$HOME/ke2e-marker"
            echo "E2E-RUNNERS $(ps -eo args= | grep -c '[o]auth.client' || true)"
            gateway="$(ip route | awk '/^default/ {print $3; exit}')"
            if timeout 3 bash -c "</dev/tcp/$gateway/22" 2>/dev/null; then echo "E2E-MAC reachable"; else echo "E2E-MAC closed"; fi
            if sudo -n grep -rqsI 'oauth.client.secret' '/Volumes/My Shared Files' /etc/zshenv; then
              echo "E2E-SECRET found"
            else
              echo "E2E-SECRET none"
            fi
            echo "E2E-VARIABLE ${BITBUCKET_BUILD_NUMBER:-missing}"
            """

        @Test("Linux steps run in fresh, sealed VMs, a failing one included, and nothing is left behind")
        func linuxStepsRunOutsideTheRunner() async throws {
            try await Lane.with(forge: .bitbucket, runtime: .tartLinux, options: Self.options()) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                try await Self.start(lane)
                for name in ["first", "second"] {
                    let (_, proof) = try await lane.runJob(name: name, extraStep: Self.look, timeout: 900)
                    print("[bitbucket] strict Linux, \(name): \(proof)")
                    #expect(proof.hasPrefix("Linux"), "\(proof)")
                    #expect(try await fixture.logLines(prefix: "E2E-GUEST ").last == "E2E-GUEST fresh")
                    #expect(try await fixture.logLines(prefix: "E2E-RUNNERS ").last == "E2E-RUNNERS 0")
                    #expect(try await fixture.logLines(prefix: "E2E-MAC ").last == "E2E-MAC closed")
                    #expect(try await fixture.logLines(prefix: "E2E-SECRET ").last == "E2E-SECRET none")
                    // The step's variables reach a Linux guest's zsh too (`/etc/zsh/zshenv`).
                    #expect(try await fixture.logLines(prefix: "E2E-VARIABLE ").last != "E2E-VARIABLE missing")
                }
                let runners = try await fixture.logLines(prefix: "Runner name: ")
                #expect(Set(runners).count == 1, "not one runner for both steps: \(runners)")

                try await lane.fixture.pushWorkflow(
                    name: "boom", runtime: .tartLinux, nonce: E2E.randomID(), script: "exit 1")
                try await eventually("Bitbucket to report the step failed", timeout: 900, interval: 4) {
                    try await fixture.runStatuses().last == "failure" ? true : nil
                }
                let (_, proof) = try await lane.runJob(name: "after-failure", timeout: 900)
                #expect(proof.hasPrefix("Linux"), "the fleet did not recover from a failed step")

                try await eventually("the step's VM to be deleted", timeout: 240, interval: 3) {
                    await Instances.tartClones(prefix: Instances.ownPrefix).isEmpty ? true : nil
                }
                let token = await fixture.token
                #expect(!lane.sandbox.log().contains(token), "the access token leaked into the log")
                #expect(lane.daemon?.isRunning == true)
                print("[bitbucket] ANSWER: yes, kinhin runs Bitbucket Linux steps under isolation: strict")
            }
        }

        /// A root step leaves links to a canary of the Mac and a tampered `/etc/zshenv`, and mounts the shares a second
        /// time to look for anything beyond its own folders. The next step says what reached it.
        @Test("a hostile Linux step carries nothing of the Mac or of itself to the next step")
        func hostileLinuxStepLeaksNothing() async throws {
            try await Lane.with(forge: .bitbucket, runtime: .tartLinux, options: Self.options()) { lane in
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
                    sudo -n sh -c 'echo "echo E2E-TAMPERED" >> /etc/zshenv'
                    sudo -n mkdir -p /mnt/again
                    sudo -n mount -t virtiofs com.apple.virtio-fs.automount /mnt/again
                    echo "E2E-SHARES $(ls -A /mnt/again | sort | tr '\\n' ' ')"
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
                    """
                try await fixture.pushPipeline(
                    name: "hostile-linux", labels: fixture.jobLabels(for: .tartLinux), nonce: E2E.randomID(),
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
                print("[bitbucket] hostile Linux: \(status); \(leaks); \(shares)")
                #expect(try await fixture.logLines(prefix: "E2E-PLANTED ") == ["E2E-PLANTED yes"])
                #expect(!leaks.contains { $0.hasSuffix(" yes") }, "a step read the Mac's canary: \(leaks)")
                // Only the step's own folders are behind the tag.
                let allowed: Set<String> = ["tmp", "build", "artifact", "cache", "ssh"]
                let seen = Set(
                    shares.flatMap { $0.dropFirst("E2E-SHARES ".count).split(separator: " ").map(String.init) })
                #expect(seen.isSubset(of: allowed), "the guest saw more than its folders: \(seen)")
                if status == "success" {
                    #expect(try await fixture.logLines(prefix: "E2E-ARTIFACT ") == ["E2E-ARTIFACT kept"])
                    #expect(try await fixture.logLines(prefix: "E2E-STALE ") == ["E2E-STALE none"])
                }
                #expect(try String(contentsOf: canary, encoding: .utf8) == text)
                #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["canary"])

                try await eventually("the step's VM to be deleted", timeout: 240, interval: 3) {
                    await Instances.tartClones(prefix: Instances.ownPrefix).isEmpty ? true : nil
                }
                let token = await fixture.token
                #expect(!lane.sandbox.log().contains(token), "the access token leaked into the log")
            }
        }
    }
}
