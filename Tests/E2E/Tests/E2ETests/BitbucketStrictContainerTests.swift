import CryptoKit
import E2ESupport
import Foundation
import Testing

extension Infra {
    /// `isolation: strict` on Bitbucket with each step in a fresh Apple container: the runner stays on this Mac in its
    /// `macos-tart` mode, and the helper answers its `tart` and `sshpass` calls with `container run`, `container exec`
    /// and `container delete` (`AppleContainerStepEnvironment`). kinhin refuses this until it has passed here, so the
    /// lane turns it on with the debug build's `KINHIN_OUTSIDE_CONTAINER_STEPS`.
    ///
    /// The first test is the ordinary run with two steps back to back; the second is a hostile step. Both are the live
    /// run that has to pass before `StepPairings.liveTested` may list `.bitbucketAppleContainer`.
    @Suite(
        "Bitbucket steps in Apple containers under strict", .tags(.security, .lifecycle), .serialized,
        .enabled(
            if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")
                && RuntimeKind.appleContainer.isAvailable))
    struct BitbucketStrictContainerTests {
        private static func options() -> Lane.Options {
            var options = Lane.Options()
            options.minRunners = 1
            options.maxRunners = 1
            options.extraConfig = "isolation: strict"
            options.startDaemon = false
            options.environment["KINHIN_OUTSIDE_CONTAINER_STEPS"] = "1"
            return options
        }

        /// What Atlassian's runner calls in a step that the lane's image lacks, layered onto it under the same name.
        private static func addStepTools(to image: String) async throws {
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("ke2e-step-image-\(E2E.randomID())", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }  // scratch; a leftover is harmless
            let dockerfile = """
                FROM \(image)
                RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
                  zsh rsync git sudo && rm -rf /var/lib/apt/lists/*

                """
            try Data(dockerfile.utf8).write(to: folder.appendingPathComponent("Dockerfile"))
            let built = try await Shell.run("container", ["build", "--tag", image, folder.path], timeout: 1200)
            try #require(built.ok, "adding the step's tools failed: \(built.output.suffix(2000))")
        }

        /// The runner on the Mac, the step image, then the daemon.
        private static func start(_ lane: Lane) async throws {
            let installed = try await lane.sandbox.kinhin(["setup", "repair", "host-agent"], timeout: 900)
            try #require(installed.ok, "host agent install failed: \(installed.output)")
            try await addStepTools(to: lane.image)
            try await lane.startDaemon()
        }

        /// What the step finds in its container. The runner's secret would be in a file of the shares, as an argument
        /// written down, if it reached them.
        private static let look = """
            if [ -e "$HOME/ke2e-marker" ]; then echo "E2E-GUEST used"; else echo "E2E-GUEST fresh"; fi
            touch "$HOME/ke2e-marker"
            echo "E2E-HOST $(cat /proc/sys/kernel/random/boot_id)"
            echo "E2E-RUNNERS $(ps -eo args= | grep -c '[o]auth.client' || true)"
            gateway="$(ip route | awk '/^default/ {print $3; exit}')"
            if timeout 3 bash -c "</dev/tcp/$gateway/22" 2>/dev/null; then echo "E2E-MAC reachable"; else echo "E2E-MAC closed"; fi
            if grep -rqsI 'oauth.client.secret' '/Volumes/My Shared Files' /etc/zshenv; then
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
                    #expect(try await fixture.logLines(prefix: "E2E-GUEST ").last == "E2E-GUEST fresh")
                    #expect(try await fixture.logLines(prefix: "E2E-RUNNERS ").last == "E2E-RUNNERS 0")
                    #expect(try await fixture.logLines(prefix: "E2E-MAC ").last == "E2E-MAC closed")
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

                try await eventually("the step's container to be deleted", timeout: 240, interval: 3) {
                    await Instances.appleContainers(image: lane.image).isEmpty ? true : nil
                }
                let token = await fixture.token
                #expect(!lane.sandbox.log().contains(token), "the access token leaked into the log")
                #expect(lane.daemon?.isRunning == true)
                print(
                    "[bitbucket] ANSWER: yes, kinhin runs Bitbucket steps in Apple containers under isolation: strict")
            }
        }

        /// A root step leaves links to a canary of the Mac and a tampered `/etc/zshenv`, and looks for any mount beyond
        /// its own folders. The next step says what reached it.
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
                    echo "echo E2E-TAMPERED" >> /etc/zshenv
                    echo "E2E-SHARES $(ls -A '/Volumes/My Shared Files' | sort | tr '\\n' ' ')"
                    echo "E2E-MOUNTS $(awk '$3 == "virtiofs" {print $2}' /proc/mounts | sort | tr '\\n' ' ')"
                    echo "E2E-CAPS $(grep CapEff /proc/self/status | awk '{print $2}')"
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
                #expect(!leaks.contains { $0.hasSuffix(" yes") }, "a step read the Mac's canary: \(leaks)")
                // Only the step's own folders are shared, and nothing else of the Mac is mounted.
                let allowed: Set<String> = ["tmp", "build", "artifact", "cache", "ssh"]
                let seen = Set(
                    shares.flatMap { $0.dropFirst("E2E-SHARES ".count).split(separator: " ").map(String.init) })
                #expect(seen.isSubset(of: allowed), "the container saw more than its folders: \(seen)")
                let mounted = Set(
                    mounts.flatMap { $0.dropFirst("E2E-MOUNTS ".count).split(separator: " ").map(String.init) })
                #expect(
                    mounted.allSatisfy { $0.hasPrefix("/Volumes/My") }, "a mount beyond the step's folders: \(mounted)")
                if status == "success" {
                    #expect(try await fixture.logLines(prefix: "E2E-ARTIFACT ") == ["E2E-ARTIFACT kept"])
                    #expect(try await fixture.logLines(prefix: "E2E-STALE ") == ["E2E-STALE none"])
                }
                #expect(try String(contentsOf: canary, encoding: .utf8) == text)
                #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["canary"])

                try await eventually("the step's container to be deleted", timeout: 240, interval: 3) {
                    await Instances.appleContainers(image: lane.image).isEmpty ? true : nil
                }
                let token = await fixture.token
                #expect(!lane.sandbox.log().contains(token), "the access token leaked into the log")
            }
        }
    }
}
