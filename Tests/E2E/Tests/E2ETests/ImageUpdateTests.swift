import E2ESupport
import Foundation
import Testing

extension Infra {
    /// `kinhin image update` for the Linux images, against the real Docker and Apple container runtimes and the real
    /// Docker Hub: the first check takes a baseline, a stale record is found and rebuilt from the registry base, and a
    /// base pinned to a digest is left alone. No forge and no daemon: the command reads the sandbox's config and its
    /// `state/baked-images.json`, asks the registry, and bakes with the real runtime.
    ///
    /// The "newer version" is made up on purpose. The suite cannot make Docker Hub publish a new Ubuntu, so it
    /// writes an old digest into the record and lets kinhin discover that the registry serves something else.
    @Suite(
        "Image updates for the Linux images", .tags(.lifecycle),
        .enabled(if: E2E.dockerAvailable || E2E.appleContainerAvailable, "needs Docker or Apple container"))
    struct ImageUpdateTests {
        /// The public base both runtimes bake on. The check only reads its digest from Docker Hub.
        static let base = "ubuntu:24.04"
        /// A digest no registry serves, standing in for an older bake.
        static let oldDigest = "sha256:" + String(repeating: "0", count: 64)

        static let runtimes: [RuntimeKind] = [
            (RuntimeKind.docker, E2E.dockerAvailable),
            (RuntimeKind.appleContainer, E2E.appleContainerAvailable),
        ].compactMap { runtime, available in
            available && E2E.selected("KINHIN_E2E_RUNTIMES", runtime.rawValue) ? runtime : nil
        }

        /// The key `kinhin image update` tracks the image by, which is also its name in `baked-images.json`.
        private static func key(_ runtime: RuntimeKind, _ tag: String) -> String {
            runtime == .docker ? "docker:\(tag)" : "container:\(tag)"
        }

        private static func config(_ runtime: RuntimeKind, tag: String, base: String = Self.base) -> String {
            let runtimeSection =
                runtime == .docker
                ? """
                docker:
                  image: "\(tag)"
                  base_image: "\(base)"
                  max_slots: 1
                """
                : """
                container:
                  image: "\(tag)"
                  base_image: "\(base)"
                  cpus: 2
                  memory_gb: 2
                """
            return """
                version: 1
                accounts:
                  - name: github
                    forge: github
                    scope: acme/widgets
                image_updates:
                  mode: notify
                runtimes:
                  default: \(runtime.kinhinRuntime)
                \(runtimeSection)

                """
        }

        private func withImage<T>(
            _ runtime: RuntimeKind, base: String = Self.base, _ body: (Sandbox, String) async throws -> T
        ) async throws -> T {
            let sandbox = try Sandbox()
            // The bake installs the agent of every forge with a stored token; a placeholder is enough to download it.
            sandbox.setToken("e2e-placeholder-token", account: "github")
            let tag = "ke2e-update-\(runtime.rawValue)-\(E2E.randomID())".lowercased()
            try sandbox.writeConfig(Self.config(runtime, tag: tag, base: base))
            defer {
                sandbox.dispose()
                Task { await Self.removeImage(runtime, tag: tag) }
            }
            return try await body(sandbox, tag)
        }

        private static func removeImage(_ runtime: RuntimeKind, tag: String) async {
            if runtime == .docker {
                _ = try? await Shell.run("docker", ["rmi", "-f", tag], timeout: 120)
            } else {
                _ = try? await Shell.run("container", ["image", "delete", tag], timeout: 120)
            }
        }

        private static func imageExists(_ runtime: RuntimeKind, tag: String) async -> Bool {
            if runtime == .docker {
                return (try? await Shell.run("docker", ["image", "inspect", tag], timeout: 60))?.ok ?? false
            }
            let listed = try? await Shell.run("container", ["image", "list"], timeout: 60)
            return listed?.stdout.contains(tag) ?? false
        }

        private func bakedRecords(_ sandbox: Sandbox) throws -> [[String: Any]] {
            let url = sandbox.supportDirectory.appendingPathComponent("state/baked-images.json")
            let data = try Data(contentsOf: url)
            return try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        }

        /// Rewrites the record so the image looks baked from `digest`, the way an older bake would have left it.
        private func pretendBakedFrom(
            _ digest: String, runtime: RuntimeKind, tag: String, sandbox: Sandbox
        ) throws {
            let record: [String: Any] = [
                "image": Self.key(runtime, tag), "source": Self.base, "digests": [digest],
                "bakedAt": "2026-01-01T00:00:00Z",
            ]
            let data = try JSONSerialization.data(withJSONObject: [record])
            try data.write(to: sandbox.supportDirectory.appendingPathComponent("state/baked-images.json"))
        }

        // MARK: Baseline

        @Test(
            "the first check takes a baseline and the second finds nothing newer", arguments: runtimes)
        func firstCheckTakesABaseline(_ runtime: RuntimeKind) async throws {
            try await withImage(runtime) { sandbox, tag in
                let first = try await sandbox.kinhin(["image", "update", "--image", tag], timeout: 120)
                try #require(first.ok, "image update failed: \(first.output)")
                #expect(first.output.contains("baseline"), "expected a baseline on the first check: \(first.output)")

                let record = try #require(try bakedRecords(sandbox).first)
                #expect(record["image"] as? String == Self.key(runtime, tag))
                #expect(record["source"] as? String == Self.base)
                let digests = try #require(record["digests"] as? [String])
                #expect(digests.count == 1 && digests[0].hasPrefix("sha256:"), "digests: \(digests)")

                let second = try await sandbox.kinhin(["image", "update", "--image", tag], timeout: 120)
                #expect(second.ok, "second check failed: \(second.output)")
                #expect(second.output.contains("up to date"), "expected up to date: \(second.output)")
                #expect(
                    !(await Self.imageExists(runtime, tag: tag)), "a check must not build the image (\(runtime))")
            }
        }

        // MARK: Stale record

        @Test(
            "a stale record is reported, then rebuilt from the registry base and recorded", arguments: runtimes)
        func aStaleImageIsRebuilt(_ runtime: RuntimeKind) async throws {
            try await withImage(runtime) { sandbox, tag in
                let baseline = try await sandbox.kinhin(["image", "update", "--image", tag], timeout: 120)
                try #require(baseline.ok, "baseline failed: \(baseline.output)")
                try pretendBakedFrom(Self.oldDigest, runtime: runtime, tag: tag, sandbox: sandbox)

                let check = try await sandbox.kinhin(["image", "update", "--image", tag], timeout: 120)
                #expect(check.ok, "check failed: \(check.output)")
                #expect(check.output.contains("newer version available"), "not reported stale: \(check.output)")
                #expect(
                    !(await Self.imageExists(runtime, tag: tag)), "--check only reports; it must not build")

                // A real bake: the base layers, the runner agent and the commit. Slow on a cold cache.
                let apply = try await sandbox.kinhin(["image", "update", "--apply", "--image", tag], timeout: 1800)
                try #require(apply.ok, "image update --apply failed (\(apply.status)):\n\(apply.output.suffix(2000))")
                #expect(apply.output.contains("image ready"), "no ready line: \(apply.output.suffix(400))")
                #expect(await Self.imageExists(runtime, tag: tag), "the rebuilt image \(tag) is missing (\(runtime))")

                let record = try #require(try bakedRecords(sandbox).first)
                let digests = try #require(record["digests"] as? [String])
                #expect(digests.first != Self.oldDigest, "the record still names the old digest: \(digests)")
                #expect(digests.contains(Self.oldDigest), "the earlier digest is kept for a rollback: \(digests)")

                let after = try await sandbox.kinhin(["image", "update", "--image", tag], timeout: 120)
                #expect(after.output.contains("up to date"), "still stale after the update: \(after.output)")
            }
        }

        // MARK: Pinned and unknown

        @Test("a base pinned to a digest is never checked", arguments: runtimes)
        func aPinnedBaseIsLeftAlone(_ runtime: RuntimeKind) async throws {
            let pinned = "\(Self.base)@\(Self.oldDigest)"
            try await withImage(runtime, base: pinned) { sandbox, tag in
                let result = try await sandbox.kinhin(["image", "update"], timeout: 60)
                #expect(result.ok, "image update failed: \(result.output)")
                #expect(
                    result.output.contains("no image has a registry source"),
                    "a pinned image was checked: \(result.output)")
                #expect(
                    !FileManager.default.fileExists(
                        atPath: sandbox.supportDirectory.appendingPathComponent("state/baked-images.json").path),
                    "nothing may be recorded for a pinned image")
            }
        }

        @Test("an image that is not configured is a usage error", arguments: runtimes)
        func anUnknownImageIsAUsageError(_ runtime: RuntimeKind) async throws {
            try await withImage(runtime) { sandbox, _ in
                let result = try await sandbox.kinhin(["image", "update", "--image", "not-an-image"], timeout: 60)
                #expect(result.status == 2, "exit \(result.status): \(result.output)")
                #expect(result.output.contains("nothing to check"), "unexpected output: \(result.output)")
            }
        }

        @Test("--check and --apply together are a usage error")
        func checkAndApplyConflict() async throws {
            let sandbox = try Sandbox()
            defer { sandbox.dispose() }
            let result = try await sandbox.kinhin(["image", "update", "--check", "--apply"], timeout: 60)
            #expect(result.status == 2, "exit \(result.status): \(result.output)")
        }
    }
}
