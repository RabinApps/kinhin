import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class ToolchainAddTests: XCTestCase {
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin add \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        // Temp dir; a leftover is harmless.
        try? FileManager.default.removeItem(at: workDir)
    }

    private let base = """
        accounts:
          - name: github
            forge: github
            scope: acme/api
        labels: [self-hosted, macos]
        max_runners: 2
        image: tahoe-base

        """

    private let pools = """
        container:
          image: kinhin-ci-linux
          labels: [linux]
          # inherited by every pool
          toolchains:
            specs: ["jq"]
          pools:
            small: {}
            twin:
              labels: [twin]  # keep
            big:
              image: kinhin-ci-big
              labels: [big]
              toolchains:  # what big bakes
                specs: ["go@1.22"]
              memory_gb: 8

        """

    private func record(
        _ id: String, runtime: RuntimeID = .tart, phase: VMPhase = .ready, image: String? = nil, pool: String? = nil
    ) -> VMRecord {
        var record = VMRecord(id: id, phase: phase)
        record.runtimeID = runtime
        record.image = image
        record.pool = pool
        return record
    }

    private func service(
        _ url: URL, records: [VMRecord] = [], updateImage: @escaping ToolchainAdd.ImageUpdate = { _, _ in },
        exec: @escaping ToolchainAdd.GuestExec = { _, _ in ShellResult(exitCode: 0, stdout: "", stderr: "") }
    ) -> ToolchainAdd {
        let directory: URL = workDir
        return ToolchainAdd(
            configURL: url, records: { records }, bakedImages: { BakedImageStore(directory: directory) },
            updateImage: updateImage, exec: exec, host: .macOS())
    }

    // MARK: - Config

    func testAddsATopLevelBlockAndKeepsEverythingElse() throws {
        let config = try ConfigLoader.parse(base, host: .macOS())
        let target = try ToolchainAdd.target(named: nil, in: config)
        let plan = try ToolchainAdd.plan(adding: ["go@1.23", "flutter"], to: target.existing, platform: .macOS)
        let yaml = try ToolchainAdd.updatedYAML(base, target: target, merged: plan.merged)
        XCTAssertTrue(yaml.hasPrefix(base.trimmingCharacters(in: .newlines)), yaml)
        let written = try ConfigLoader.parse(yaml, host: .macOS())
        XCTAssertEqual(written.toolchains?.specs, ["go@1.23"])
        XCTAssertEqual(written.toolchains?.stacks, ["flutter"])
    }

    func testRewritesOnlyThePoolsOwnBlock() throws {
        let yaml = base + pools
        let target = try ToolchainAdd.target(named: "big", in: try ConfigLoader.parse(yaml, host: .macOS()))
        let plan = try ToolchainAdd.plan(adding: ["go@1.23", "jq"], to: target.existing, platform: .linux)
        let updated = try ToolchainAdd.updatedYAML(yaml, target: target, merged: plan.merged)
        XCTAssertEqual(
            updated,
            yaml.replacingOccurrences(
                of: #"specs: ["go@1.22"]"#, with: #"specs: ["go@1.23", "jq"]"#))
    }

    /// Pools sharing an image must agree, and an inheriting pool keeps what it inherited.
    func testPoolsSharingAnImageAllGetTheBlock() throws {
        let yaml = base + pools
        let target = try ToolchainAdd.target(named: "small", in: try ConfigLoader.parse(yaml, host: .macOS()))
        let plan = try ToolchainAdd.plan(adding: ["go"], to: target.existing, platform: .linux)
        let updated = try ToolchainAdd.updatedYAML(yaml, target: target, merged: plan.merged)
        let container = try XCTUnwrap(try ConfigLoader.parse(updated, host: .macOS()).container)
        XCTAssertEqual(container.pool(named: "small").toolchains?.specs, ["jq", "go"])
        XCTAssertEqual(container.pool(named: "twin").toolchains?.specs, ["jq", "go"])
        XCTAssertEqual(container.pool(named: "big").toolchains?.specs, ["go@1.22"])
        XCTAssertEqual(container.toolchains?.specs, ["jq"])
        XCTAssertTrue(updated.contains("labels: [twin]  # keep"), updated)
        XCTAssertTrue(updated.contains("# inherited by every pool"), updated)
    }

    func testAddsToAnImagesEntry() throws {
        let yaml =
            base + """
                images:
                  - name: xcode  # big one
                    labels: [xcode]
                  - name: other
                    labels: [other]
                poll_interval: 20
                """
        let target = try ToolchainAdd.target(named: "xcode", in: try ConfigLoader.parse(yaml, host: .macOS()))
        let plan = try ToolchainAdd.plan(adding: ["go"], to: target.existing, platform: .macOS)
        let updated = try ToolchainAdd.updatedYAML(yaml, target: target, merged: plan.merged)
        let images = try ConfigLoader.parse(updated, host: .macOS()).images
        XCTAssertEqual(images.map(\.toolchains?.specs), [["go"], nil])
        XCTAssertTrue(updated.contains("- name: xcode  # big one"), updated)
    }

    func testAOneLineSectionIsRefused() throws {
        let yaml = base + "docker: {image: kinhin-ci-linux}\n"
        let target = try ToolchainAdd.target(named: "docker", in: try ConfigLoader.parse(yaml, host: .macOS()))
        XCTAssertThrowsError(try ToolchainAdd.updatedYAML(yaml, target: target, merged: .init(specs: ["go"])))
    }

    // MARK: - Selection

    func testUnknownIDsAreRejected() {
        XCTAssertThrowsError(
            try ToolchainAdd.plan(adding: ["go", "nope", "ubi:a/b"], to: .init(), platform: .macOS)
        ) { error in
            XCTAssertEqual(
                error as? ToolchainAddError,
                .usage("unknown toolchain id: nope, ubi:a/b (see: kinhin toolchains)"))
        }
    }

    func testABareIDKeepsTheListedVersion() throws {
        let plan = try ToolchainAdd.plan(adding: ["node"], to: .init(specs: ["node@22"]), platform: .macOS)
        XCTAssertEqual(plan.merged.specs, ["node@22"])
        XCTAssertEqual(plan.requested.specs, ["node@22"])
    }

    // MARK: - Run

    func testRunWritesTheConfigAndReportsEveryInstanceItCouldNotUpdate() async throws {
        let url = workDir.appendingPathComponent("config.yaml")
        try base.write(to: url, atomically: true, encoding: .utf8)
        let records = [
            record("kinhin-a"), record("kinhin-b", phase: .busy), record("kinhin-c", phase: .booting),
            record("kinhin-d", image: "kinhin-project-x"), record("kinhin-e", runtime: .docker),
        ]
        let service = service(
            url, records: records,
            exec: { record, _ in
                ShellResult(exitCode: record.id == "kinhin-b" ? 1 : 0, stdout: "", stderr: "disk full")
            })
        let report = try await service.run(ids: ["go@1.23"], pool: nil)
        XCTAssertEqual(report.updated, ["kinhin-a"])
        XCTAssertEqual(report.skipped.map(\.id), ["kinhin-b", "kinhin-c", "kinhin-d"])
        XCTAssertTrue(report.skipped[0].reason.contains("disk full"), report.skipped[0].reason)
        XCTAssertFalse(report.isComplete)
        XCTAssertEqual(try ConfigLoader.load(from: url, host: .macOS()).toolchains?.specs, ["go@1.23"])
    }

    func testARejectedSelectionWritesAndInstallsNothing() async throws {
        let url = workDir.appendingPathComponent("config.yaml")
        try base.write(to: url, atomically: true, encoding: .utf8)
        let records = [record("kinhin-a")]
        let service = service(
            url, records: records, updateImage: { _, _ in XCTFail("no image may change") },
            exec: { _, _ in
                XCTFail("nothing may run")
                return ShellResult(exitCode: 0, stdout: "", stderr: "")
            })
        do {
            _ = try await service.run(ids: ["elixir"], pool: nil)
            XCTFail("elixir needs erlang listed")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("requires erlang"), error.localizedDescription)
        }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), base)
    }

    // MARK: - Image

    func testTheImageGetsOnlyTheNewToolsAndTheyAreRecorded() async throws {
        let url = workDir.appendingPathComponent("config.yaml")
        try (base + "toolchains:\n  specs: [\"jq\"]\n").write(to: url, atomically: true, encoding: .utf8)
        BakedImageStore(directory: workDir).recordToolchains(image: "tahoe-base", source: "src", toolchains: ["jq"])
        let added = Locked<[[String]]>([])
        let service = service(
            url,
            updateImage: { target, requested in
                added.withLock { $0.append([target.imageName] + requested.entries) }
            })
        let first = try await service.run(ids: ["jq", "yamllint"], pool: nil)
        let again = try await service.run(ids: ["yamllint"], pool: nil)
        XCTAssertEqual(first.image, .updated)
        XCTAssertEqual(again.image, .alreadyThere)
        XCTAssertEqual(added.withLock { $0 }, [["tahoe-base", "jq", "yamllint"]])
        let record = BakedImageStore(directory: workDir).record(for: "tahoe-base")
        XCTAssertEqual(record?.toolchains, ["jq", "yamllint"])
        XCTAssertEqual(record?.source, "src")
    }

    func testAVersionChangeIsAppliedToTheImageAfterAnEarlierVersion() async throws {
        let url = workDir.appendingPathComponent("config.yaml")
        try base.write(to: url, atomically: true, encoding: .utf8)
        let added = Locked<[String]>([])
        let service = service(
            url,
            updateImage: { _, requested in added.withLock { $0.append(contentsOf: requested.entries) } })
        _ = try await service.run(ids: ["node@22"], pool: nil)
        _ = try await service.run(ids: ["node@24"], pool: nil)
        // The image still lists node@22 from the first add: going back to it must still update the image.
        let back = try await service.run(ids: ["node@22"], pool: nil)
        XCTAssertEqual(back.image, .updated)
        XCTAssertEqual(added.withLock { $0 }, ["node@22", "node@24", "node@22"])
        XCTAssertEqual(BakedImageStore(directory: workDir).record(for: "tahoe-base")?.toolchains, ["node@22"])
    }

    func testAnOldMultiVersionRecordIsUpdatedWhenItIsNotAtTheRequestedVersion() async throws {
        let url = workDir.appendingPathComponent("config.yaml")
        try base.write(to: url, atomically: true, encoding: .utf8)
        // Written by the code before entries were replaced: the image runs node@24, the last one listed.
        BakedImageStore(directory: workDir).recordToolchains(
            image: "tahoe-base", source: "src", toolchains: ["node@22", "node@24"])
        let added = Locked<[String]>([])
        let service = service(
            url, updateImage: { _, requested in added.withLock { $0.append(contentsOf: requested.entries) } })
        let back = try await service.run(ids: ["node@22"], pool: nil)
        XCTAssertEqual(back.image, .updated)
        XCTAssertEqual(added.withLock { $0 }, ["node@22"])
        XCTAssertEqual(BakedImageStore(directory: workDir).record(for: "tahoe-base")?.toolchains, ["node@22"])
    }

    func testAnOldMultiVersionRecordAtItsLastVersionIsLeftAlone() async throws {
        let url = workDir.appendingPathComponent("config.yaml")
        try base.write(to: url, atomically: true, encoding: .utf8)
        BakedImageStore(directory: workDir).recordToolchains(
            image: "tahoe-base", source: "src", toolchains: ["node@22", "node@24"])
        let service = service(url, updateImage: { _, _ in XCTFail("the image is already at node@24") })
        let report = try await service.run(ids: ["node@24"], pool: nil)
        XCTAssertEqual(report.image, .alreadyThere)
    }

    func testTheRecordHoldsOneEntryPerToolAfterAVersionChange() {
        XCTAssertEqual(ToolchainAdd.replacing(["node@24", "jq"], with: ["node@22"]), ["jq", "node@22"])
        XCTAssertEqual(ToolchainAdd.replacing([], with: ["jq", "yamllint"]), ["jq", "yamllint"])
        XCTAssertEqual(ToolchainAdd.replacing(["pnpm@9"], with: ["pnpm@10"]), ["pnpm@10"])
    }

    func testAPinnedNpmGlobalIsCheckedAgainstItsVersion() throws {
        let target = try ToolchainAdd.target(named: nil, in: try ConfigLoader.parse(base, host: .macOS()))
        let mac = ToolchainAdd.installScript(requested: .init(specs: ["pnpm@10"]), target: target)
        XCTAssertTrue(mac.contains("npm ls -g --depth=0 'pnpm@10' >/dev/null 2>&1"), mac)
        XCTAssertFalse(mac.contains("npm ls -g --depth=0 'pnpm' >/dev/null"), mac)
        XCTAssertTrue(mac.contains("npm install -g 'pnpm@10'"), mac)
    }

    func testAFailedImageUpdateIsReportedAndNotRecorded() async throws {
        let url = workDir.appendingPathComponent("config.yaml")
        try base.write(to: url, atomically: true, encoding: .utf8)
        let service = service(url, updateImage: { _, _ in throw ToolchainAddError.usage("no free VM") })
        let report = try await service.run(ids: ["yamllint"], pool: nil)
        XCTAssertEqual(report.image, .failed("no free VM"))
        XCTAssertFalse(report.isComplete)
        XCTAssertNil(BakedImageStore(directory: workDir).record(for: "tahoe-base"))
    }

    func testATartImageIsClonedGivenTheToolsAndSwappedIn() async throws {
        let tart = FakeTart()
        let ssh = FakeSSH()
        var options = ImagePreparer.Options(target: "tahoe-base")
        options.toolchains = .init(specs: ["yamllint"])
        options.shareCache = false
        options.guestOS = .macOS
        try await ImagePreparer(tart: tart, ssh: ssh).addToolchains(options)
        XCTAssertEqual(ssh.scripts.count, 2, "the install and the disk flush, no agents: \(ssh.scripts)")
        XCTAssertTrue(ssh.scripts[0].contains("brew install"), ssh.scripts[0])
        let images = try await tart.list().map(\.name)
        XCTAssertTrue(images.contains("tahoe-base"), "\(images)")
        XCTAssertFalse(images.contains { $0.hasPrefix(ImagePreparer.scratchPrefix) }, "\(images)")
    }

    func testAContainerImageGetsOneLayerOnItself() async throws {
        let shell = FakeShell()
        let target = try ToolchainAdd.target(named: "big", in: try ConfigLoader.parse(base + pools, host: .macOS()))
        try await ToolchainAdd.layerImage(
            target, adding: .init(specs: ["go"]), binary: "/bin/container", platform: .arm64,
            timeout: 5400, shell: shell)
        XCTAssertEqual(shell.timeouts.last, 5400)
        XCTAssertEqual(shell.calls.first, ["/bin/container", "image", "inspect", "kinhin-ci-big"])
        XCTAssertEqual(shell.calls.last?.prefix(4), ["/bin/container", "build", "--tag", "kinhin-ci-big"])
    }

    func testAnUnbuiltContainerImageIsNotBuiltFromTheRegistry() async throws {
        let shell = FakeShell()
        shell.failOn = "inspect"
        let target = try ToolchainAdd.target(named: "big", in: try ConfigLoader.parse(base + pools, host: .macOS()))
        do {
            try await ToolchainAdd.layerImage(
                target, adding: .init(specs: ["go"]), binary: "/bin/container", platform: nil, shell: shell)
            XCTFail("expected a refusal")
        } catch {
            XCTAssertEqual(shell.calls.count, 1)
        }
    }

    // MARK: - Guest script

    func testHostExecReachesATartVMThroughTheGuestAgentAsItsOwner() async throws {
        let shell = FakeShell()
        let tart = workDir.appendingPathComponent("tart")
        try "#!/bin/sh\n".write(to: tart, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tart.path)
        _ = try await ToolchainAdd.hostExec(tartPath: tart.path, shell: shell)(record("kinhin-a"), "true")
        let argv = try XCTUnwrap(shell.calls.first)
        XCTAssertEqual(
            Array(argv.dropFirst()),
            ["exec", "-i", "kinhin-a", "sudo", "-H", "-u", "admin", "/bin/bash", "-ls", "<stdin>", "true"])
    }

    /// Runs the macOS script under bash with stub installers: the guest user installs, then each runner user that
    /// exists does, in its own home.
    func testInstallScriptReachesTheGuestUserAndEveryRunnerUser() async throws {
        let target = try ToolchainAdd.target(named: nil, in: try ConfigLoader.parse(base, host: .macOS()))
        let script = ToolchainAdd.installScript(requested: .init(specs: ["go@1.23"]), target: target)
            .replacingOccurrences(of: #"eval "printf '%s' ~$1""#, with: #"printf '%s' "$KH_HOMES/$1""#)
        let fm = FileManager.default
        let bin = workDir.appendingPathComponent("bin")
        let homes = workDir.appendingPathComponent("homes")
        let admin = workDir.appendingPathComponent("admin")
        let log = workDir.appendingPathComponent("calls.log")
        let shims = admin.appendingPathComponent(".local/share/mise/shims")
        func stub(_ name: String, in directory: URL, _ body: String) throws {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let path = directory.appendingPathComponent(name)
            try ("#!/bin/bash\n" + body + "\n").write(to: path, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path.path)
        }
        try stub("mise", in: shims, "echo \"mise $* HOME=$HOME\" >> \"$KH_LOG\"")
        try stub("go", in: shims, ":")
        try stub("uname", in: bin, "echo Darwin")
        try stub(
            "id", in: bin,
            "case \"$*\" in '-u kinhin-r1'|'-u kinhin-r2') echo 601 ;; -u) echo 501 ;; -gn*) echo staff ;; *) exit 1 ;; esac"
        )
        try stub(
            "sudo", in: bin,
            "while [ $# -gt 0 ]; do case \"$1\" in -H) shift ;; -u) shift 2 ;; --) shift; break ;; *) break ;; esac; done; exec \"$@\""
        )
        try stub("launchctl", in: bin, "shift 2; exec \"$@\"")
        try stub("chown", in: bin, ":")
        for user in ["kinhin-r1", "kinhin-r2"] {
            try fm.createDirectory(at: homes.appendingPathComponent(user), withIntermediateDirectories: true)
        }

        let result = try await Shell().run(
            [
                "/usr/bin/env", "-i", "HOME=\(admin.path)", "PATH=\(bin.path):/usr/bin:/bin", "KH_LOG=\(log.path)",
                "KH_HOMES=\(homes.path)", "/bin/bash", "-s",
            ], input: Data(script.utf8), cwd: nil, timeout: 60)
        XCTAssertTrue(result.succeeded, result.stderr)
        let calls = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        XCTAssertEqual(
            calls,
            [
                admin.path, homes.appendingPathComponent("kinhin-r1").path,
                homes.appendingPathComponent("kinhin-r2").path,
            ]
            .map { "mise use --global go@1.23 HOME=\($0)" })
    }

    func testBrewOnlyToolsAreNotInstalledPerRunnerUser() throws {
        let target = try ToolchainAdd.target(named: nil, in: try ConfigLoader.parse(base, host: .macOS()))
        let script = ToolchainAdd.installScript(requested: .init(specs: ["yamllint"]), target: target)
        XCTAssertTrue(script.contains("brew install"), script)
        XCTAssertFalse(script.contains(ToolchainAdd.userScriptDelimiter), "Homebrew's tools are shared")
    }
}
