import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class SrtLauncherTests: XCTestCase {
    private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    func testSecretsAndTheScriptStayOffTheCommandLine() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launch = try await fixture.launcher(environment: ["LANG": "en_US.UTF-8", "GITHUB_TOKEN": "leak"])
            .prepare(
                script: "echo hello", environment: ["API_KEY": "s3cret'quoted"], profile: .generic,
                directory: fixture.directory)
        let argv = launch.argv.joined(separator: " ")
        XCTAssertFalse(argv.contains("s3cret"), argv)
        XCTAssertFalse(argv.contains("echo hello"), argv)
        XCTAssertFalse(argv.contains("leak"), "only allow-listed variables are taken over")
        XCTAssertTrue(launch.argv.contains("LANG=en_US.UTF-8"))
        XCTAssertEqual(Array(launch.argv.prefix(2)), ["/usr/bin/env", "-i"])
        XCTAssertTrue(launch.argv.contains("HOME=\(fixture.directory.home.path)"))
        let path = try XCTUnwrap(launch.argv.first { $0.hasPrefix("PATH=") })
        XCTAssertTrue(path.hasPrefix("PATH=/opt/node/bin:/opt/rg/bin:"), path)
        let flag = try XCTUnwrap(launch.argv.firstIndex(of: "--settings"))
        XCTAssertEqual(launch.argv[flag + 1], fixture.directory.settingsFile.path)
        XCTAssertEqual(launch.argv[flag - 1], fixture.srt)
        XCTAssertEqual(
            Array(launch.argv[(flag - 3)..<(flag - 1)]), ["/opt/node/bin/node", fixture.directory.launcher.path],
            "srt starts through kinhin's launcher")
        let command = try XCTUnwrap(launch.argv.last)
        XCTAssertTrue(command.hasPrefix("export TMPDIR='\(fixture.directory.temporary.path)'; cd "), command)
        XCTAssertTrue(try text(fixture.directory.script).contains(#"export API_KEY='s3cret'\''quoted'"#))
        let mode = try FileManager.default.attributesOfItem(atPath: fixture.directory.script.path)[.posixPermissions]
        XCTAssertEqual(mode as? Int, 0o600)
    }

    /// `srt` has no setting for shared memory, so the launcher adds the rule to the profile `srt` hands `sandbox-exec`,
    /// and runs nothing when it cannot.
    func testTheLauncherAddsKinhinsSeatbeltRulesOrRunsNothing() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        for profile in SandboxProfile.allCases {
            XCTAssertEqual(SrtLauncher.seatbeltRules(for: profile), ["(deny ipc-posix-shm*)"], "\(profile)")
        }
        _ = try await fixture.launcher().prepare(
            script: "true", environment: ["API_KEY": "s3cret"], profile: .generic, directory: fixture.directory)
        let launcher = try text(fixture.directory.launcher)
        XCTAssertTrue(launcher.contains(#"const rules = "(deny ipc-posix-shm*)""#), launcher)
        XCTAssertTrue(launcher.contains(#"wrapped.indexOf(start + "'(version 1)")"#), launcher)
        XCTAssertTrue(launcher.contains("process.exit(\(SrtLauncher.seatbeltRefusal))"), launcher)
        XCTAssertTrue(launcher.contains(#"exec /usr/bin/sandbox-exec -p "$profile\n$rules" "$@""#), launcher)
        XCTAssertFalse(launcher.contains("s3cret"))
        let mode = try FileManager.default.attributesOfItem(atPath: fixture.directory.launcher.path)[.posixPermissions]
        XCTAssertEqual(mode as? Int, 0o600)
    }

    func testSecretsAreOwnerOnlyFilesTheScriptDoesNotName() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launch = try await fixture.launcher().prepare(
            script: "true", environment: [:], profile: .generic, directory: fixture.directory,
            secrets: ["API_KEY": "decoy-secret"])
        let file = fixture.directory.secrets.appendingPathComponent("API_KEY")
        XCTAssertEqual(try text(file), "decoy-secret")
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions]
        XCTAssertEqual(mode as? Int, 0o600)
        let script = try text(fixture.directory.script)
        XCTAssertFalse(script.contains("decoy-secret"), script)
        XCTAssertTrue(script.contains("export KINHIN_SECRETS_DIR='\(fixture.directory.secrets.path)'"), script)
        XCTAssertFalse(launch.argv.joined(separator: " ").contains("decoy-secret"))
        XCTAssertFalse(launch.policy.writable.contains { fixture.directory.secrets.path.hasPrefix($0 + "/") })
        fixture.directory.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testGitGetsAnEmptyTemplateThatTheRunMayReplace() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launch = try await fixture.launcher().prepare(
            script: "true", environment: ["GIT_TEMPLATE_DIR": "/mine"], profile: .generic,
            directory: fixture.directory)
        let template = fixture.directory.gitTemplate
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: template.path), [])
        XCTAssertFalse(launch.policy.writable.contains(template.path))
        let script = try text(fixture.directory.script)
        let ours = try XCTUnwrap(script.range(of: "export GIT_TEMPLATE_DIR='\(template.path)'"))
        let theirs = try XCTUnwrap(script.range(of: "export GIT_TEMPLATE_DIR='/mine'"))
        XCTAssertLessThan(ours.lowerBound, theirs.lowerBound)
    }

    /// `srt` refuses a settings file with a key it does not expect to be null, so the three are absent unless asked for.
    func testTLSInspectionIsWrittenOnlyWhenTheTaskAsksForIt() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        _ = try await fixture.launcher().prepare(
            script: "true", environment: [:], profile: .generic, directory: fixture.directory,
            allowedDomains: ["example.com"])
        let plain = try text(fixture.directory.settingsFile)
        for key in ["tlsTerminate", "requireHostMatch", "refuseOpaqueTunnels"] {
            XCTAssertFalse(plain.contains(key), plain)
        }
        fixture.directory.remove()
        let launch = try await fixture.launcher().prepare(
            script: "true", environment: [:], profile: .generic, directory: fixture.directory,
            allowedDomains: ["example.com"], inspectTLS: true)
        XCTAssertTrue(launch.policy.inspectsTLS)
        let inspected = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: fixture.directory.settingsFile)) as? [String: Any])
        let network = try XCTUnwrap(inspected["network"] as? [String: Any])
        XCTAssertEqual(network["requireHostMatch"] as? Bool, true)
        XCTAssertEqual(network["refuseOpaqueTunnels"] as? Bool, true)
        XCTAssertEqual((network["tlsTerminate"] as? [String: Any])?.count, 0)
    }

    func testSettingsMatchThePolicy() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launch = try await fixture.launcher().prepare(
            script: "true", environment: [:], profile: .node, directory: fixture.directory,
            allowedDomains: ["example.com"], isolatedFrom: [fixture.root.path])
        let written = try JSONDecoder().decode(
            SrtSettings.self, from: Data(contentsOf: fixture.directory.settingsFile))
        XCTAssertEqual(written, try SrtSettings(policy: launch.policy))
        XCTAssertEqual(written.network.allowedDomains, ["registry.npmjs.org", "example.com"])
    }

    private func plan(_ profile: SandboxProfile, helper: String?, detachedHost: Bool = false) throws -> SrtLauncher.Plan
    {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launcher = SrtLauncher(
            requirements: fixture.requirements(),
            host: SandboxHost(
                home: "/Users/me", darwinTemp: "/var/f/T", darwinCache: "", supportDirectory: "/Users/me/support",
                detached: detachedHost),
            callerEnvironment: [:], detachHelper: helper,
            identity: .init(user: "me", fullName: #"Me "Q" O\Brien"#, host: "mac.local"))
        return try launcher.plan(
            script: "true", environment: ["USER": "task-says"], profile: profile, directory: fixture.directory,
            tools: .init(node: "/opt/node", ripgrep: "/opt/rg", srt: "/opt/srt"), allowedDomains: [],
            isolatedFrom: [], hasSecrets: false, allowRead: [])
    }

    func testAGenericOrNodeRunStartsThroughTheDetachHelper() throws {
        for profile in [SandboxProfile.generic, .node] {
            let plan = try plan(profile, helper: "/opt/kinhin/bin/kinhin")
            XCTAssertEqual(
                Array(plan.argv.prefix(9)),
                [
                    "/opt/kinhin/bin/kinhin", "sandbox", "detach", "/bin/sh", "-c", SrtLauncher.launchdGuard, "sh",
                    "/usr/bin/env", "-i",
                ], "\(profile)")
            XCTAssertTrue(SrtLauncher.launchdGuard.hasSuffix(#"exit 98; fi; exec "$@""#))
            XCTAssertTrue(try XCTUnwrap(plan.argv.last).hasPrefix("export TMPDIR="))
            let script = String(decoding: plan.script, as: UTF8.self)
            XCTAssertTrue(script.contains("export LOGNAME='me'\n"), script)
            // The task's own variable comes later, so it wins.
            let ours = try XCTUnwrap(script.range(of: "export USER='me'\n"))
            let theirs = try XCTUnwrap(script.range(of: "export USER='task-says'\n"))
            XCTAssertLessThan(ours.lowerBound, theirs.lowerBound)
            XCTAssertEqual(
                plan.gitConfig.map { String(decoding: $0, as: UTF8.self) },
                "[user]\n\tname = \"Me \\\"Q\\\" O\\\\Brien\"\n\temail = \"me@mac.local\"\n")
        }
    }

    func testAnXcodeRunASandboxUsersRunAndARunWithoutAHelperStayAsTheyWere() throws {
        let attached = [
            try plan(.xcode, helper: "/opt/kinhin/bin/kinhin"),
            try plan(.generic, helper: "/opt/kinhin/bin/kinhin", detachedHost: true),
            try plan(.generic, helper: nil),
        ]
        for plan in attached {
            XCTAssertEqual(Array(plan.argv.prefix(2)), ["/usr/bin/env", "-i"])
            XCTAssertTrue(try XCTUnwrap(plan.argv.last).hasPrefix("export TMPDIR="))
            XCTAssertNil(plan.gitConfig)
            XCTAssertFalse(String(decoding: plan.script, as: UTF8.self).contains("LOGNAME"))
        }
    }

    func testADetachedRunFindsItsGitIdentityInItsOwnHome() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launcher = SrtLauncher(
            requirements: fixture.requirements(),
            host: SandboxHost(home: "/Users/me", darwinTemp: "", darwinCache: "", supportDirectory: "/Users/me/s"),
            callerEnvironment: [:], detachHelper: "/opt/kinhin/bin/kinhin",
            identity: .init(user: "me", fullName: " - ", host: "mac.local"))
        _ = try await launcher.prepare(
            script: "true", environment: [:], profile: .generic, directory: fixture.directory)
        let config = try text(fixture.directory.home.appendingPathComponent(".gitconfig"))
        XCTAssertEqual(config, "[user]\n\tname = \"me\"\n\temail = \"me@mac.local\"\n")
    }

    func testOnlyKinhinsOwnProgramsAreDetachHelpers() {
        XCTAssertEqual(SandboxDetach.helper(executable: "/opt/homebrew/bin/kinhin"), "/opt/homebrew/bin/kinhin")
        XCTAssertEqual(
            SandboxDetach.helper(executable: "/Applications/kinhin.app/Contents/MacOS/kinhin"),
            "/Applications/kinhin.app/Contents/MacOS/kinhin")
        XCTAssertEqual(SandboxDetach.helper(executable: "/x/.build/debug/kinhin-app"), "/x/.build/debug/kinhin-app")
        XCTAssertNil(SandboxDetach.helper(executable: "/Applications/Xcode.app/Contents/Developer/usr/bin/xctest"))
        XCTAssertNil(SandboxDetach.helper(executable: "kinhin"))
    }

    func testOnlyARunWithoutLaunchdGetsWhatItNeedsToBuild() throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        func plan(detached: Bool) throws -> SrtLauncher.Plan {
            let launcher = SrtLauncher(
                requirements: fixture.requirements(),
                host: .mac(darwinCache: "", detached: detached),
                callerEnvironment: [:])
            return try launcher.plan(
                script: "true", environment: [:], profile: .xcode, directory: fixture.directory,
                tools: .init(node: "/opt/node", ripgrep: "/opt/rg", srt: "/opt/srt"), allowedDomains: [],
                isolatedFrom: [], hasSecrets: false, allowRead: [])
        }
        func xcodebuild(_ plan: SrtLauncher.Plan) throws -> String {
            String(decoding: try XCTUnwrap(plan.shims.first { $0.name == "xcodebuild" }).contents, as: UTF8.self)
        }
        let detached = try plan(detached: true)
        let attached = try plan(detached: false)
        for path in SandboxPolicy.detachedLinkerScratch {
            XCTAssertTrue(detached.policy.writable.contains(path), path)
            XCTAssertTrue(detached.policy.readable.contains(path), path)
            XCTAssertFalse(attached.policy.writable.contains(path), path)
            XCTAssertFalse(attached.policy.readable.contains(path), path)
        }
        XCTAssertTrue(try xcodebuild(detached).contains("-DVTDisableCoreDeviceLocator=YES"))
        XCTAssertFalse(try xcodebuild(attached).contains("DVTDisableCoreDeviceLocator"))
    }

    func testXcodeGetsTheNestedSandboxShims() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        let launch = try await fixture.launcher().prepare(
            script: "swift build", environment: [:], profile: .xcode, directory: fixture.directory)
        let shims = fixture.directory.shims
        let path = try XCTUnwrap(launch.argv.first { $0.hasPrefix("PATH=") })
        XCTAssertTrue(path.hasPrefix("PATH=\(shims.path):"), path)
        XCTAssertTrue(try text(shims.appendingPathComponent("swift")).contains("--disable-sandbox"))
        let xcodebuild = try text(shims.appendingPathComponent("xcodebuild"))
        XCTAssertTrue(xcodebuild.contains("-IDEPackageSupportDisableManifestSandbox=1"))
        XCTAssertTrue(xcodebuild.contains("-IDEPackageSupportDisablePluginExecutionSandbox=1"))
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: shims.appendingPathComponent("swift").path))
        let caches = fixture.directory.derivedData.path
        let swift = try text(shims.appendingPathComponent("swift"))
        for flag in ["cache", "config", "security"] {
            XCTAssertTrue(swift.contains("--\(flag)-path '\(caches)/swiftpm/\(flag)'"), swift)
        }
        XCTAssertTrue(
            xcodebuild.contains("-packageCachePath \"'") || xcodebuild.contains("-packageCachePath '\(caches)"))
        let script = try text(fixture.directory.script)
        XCTAssertTrue(script.contains("export CFFIXED_USER_HOME='\(fixture.directory.home.path)'"), script)
        XCTAssertTrue(script.contains("export CLANG_MODULE_CACHE_PATH='\(caches)/ModuleCache'"), script)
    }

    func testOtherProfilesGetNoShims() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        _ = try await fixture.launcher().prepare(
            script: "true", environment: [:], profile: .generic, directory: fixture.directory)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: fixture.directory.shims.appendingPathComponent("swift").path))
    }

    func testRefusalsWriteNothing() async throws {
        let fixture = try SandboxFixture()
        defer { fixture.remove() }
        for (script, missing) in [("xcrun simctl list", Set<String>()), ("true", ["srt"])] {
            do {
                _ = try await fixture.launcher(missing: missing).prepare(
                    script: script, environment: [:], profile: .generic, directory: fixture.directory)
                XCTFail("expected a refusal")
            } catch is SandboxError {}
            XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.directory.root.path))
        }
    }
}
