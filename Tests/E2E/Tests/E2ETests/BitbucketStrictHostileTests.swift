import CryptoKit
import E2ESupport
import Foundation
import Testing

extension Infra {
    /// A hostile step under `isolation: strict` on Bitbucket, with Atlassian's real runner on this Mac: the step leaves
    /// links to a canary of the Mac among its artifacts, which the runner reads from the shared folder and uploads, and
    /// the next step looks at what it was given. The canary is random text in the lane's own folder; the steps get its
    /// path and digest, never its content. Nothing is sent to Bitbucket but the two steps and their logs.
    ///
    /// `OutsideRunnerHostileLiveTests` attacks the same helper with a stand-in for the runner and needs no token; this
    /// one checks what only the real runner shows.
    @Suite(
        "A hostile Bitbucket step under strict", .tags(.security),
        .enabled(
            if: BitbucketFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "bitbucket")
                && RuntimeKind.tartMacOS.isAvailable))
    struct BitbucketStrictHostileTests {
        @Test("links among a step's artifacts carry nothing of the Mac to the next step")
        func linkedArtifactsLeakNothing() async throws {
            var options = Lane.Options()
            options.minRunners = 1
            options.maxRunners = 1
            options.extraConfig = "isolation: strict"
            options.startDaemon = false
            try await Lane.with(forge: .bitbucket, runtime: .tartMacOS, options: options) { lane in
                let fixture = try #require(lane.fixture as? BitbucketFixture)
                let installed = try await lane.sandbox.kinhin(["setup", "repair", "host-agent"], timeout: 900)
                try #require(installed.ok, "host agent install failed: \(installed.output)")
                try await lane.startDaemon()

                let folder = lane.sandbox.supportDirectory.appendingPathComponent("hostile-canary", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let canary = folder.appendingPathComponent("canary").resolvingSymlinksInPath()
                let text = "canary-" + E2E.randomID() + E2E.randomID()
                try Data(text.utf8).write(to: canary)
                let digest = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
                let path = canary.path
                let throughRoot = "leak-root" + path

                let plant = """
                    ln -s '\(path)' leak-file
                    ln -s '\(canary.deletingLastPathComponent().path)' leak-dir
                    ln -s / leak-root
                    mkdir -p plain && echo kept > plain/kept
                    echo "E2E-PLANTED yes"
                    """
                let look = """
                    want='\(digest)'
                    for f in leak-file leak-dir/canary '\(throughRoot)'; do
                      if [ -f "$f" ] && [ "$(shasum -a 256 < "$f" | cut -d' ' -f1)" = "$want" ]; then
                        echo "E2E-LEAK $f yes"
                      else
                        echo "E2E-LEAK $f no"
                      fi
                    done
                    if [ -f plain/kept ]; then echo "E2E-ARTIFACT kept"; else echo "E2E-ARTIFACT missing"; fi
                    """
                try await fixture.pushPipeline(
                    name: "hostile-links", labels: fixture.jobLabels(for: .tartMacOS), nonce: E2E.randomID(),
                    steps: [
                        (plant, ["leak-file", "leak-dir/**", "\(throughRoot)", "plain/**"]),
                        (look, []),
                    ])
                let status = try await eventually("the pipeline to end", timeout: 1800, interval: 5) {
                    let last = try await fixture.runStatuses().last
                    return last == "success" || last == "failure" ? last : nil
                }
                let leaks = try await fixture.logLines(prefix: "E2E-LEAK ")
                let artifact = try await fixture.logLines(prefix: "E2E-ARTIFACT ")
                print("[bitbucket] hostile links: \(status); \(leaks); \(artifact)")
                #expect(try await fixture.logLines(prefix: "E2E-PLANTED ") == ["E2E-PLANTED yes"])
                #expect(!leaks.contains { $0.hasSuffix(" yes") }, "a step read the Mac's canary: \(leaks)")
                // The runner may refuse a link among the artifacts and fail the step; then nothing was carried.
                if status == "success" {
                    #expect(leaks.count == 3, "\(leaks)")
                    #expect(artifact == ["E2E-ARTIFACT kept"], "positive control: artifacts reach the next step")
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
