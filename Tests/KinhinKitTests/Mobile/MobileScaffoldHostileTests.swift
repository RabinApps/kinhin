import Foundation
import KinhinTestSupport
import XCTest
import Yams

@testable import KinhinKit

/// `kinhin mobile init` in a checkout someone else wrote, and what the files it writes do with signing material.
final class MobileScaffoldHostileTests: XCTestCase {
    private var work: URL!
    private var repo: URL { work.appendingPathComponent("repo") }
    private var outside: URL { work.appendingPathComponent("outside") }

    override func setUpWithError() throws {
        work = FileManager.default.temporaryDirectory.appendingPathComponent("mobile-hostile-\(UUID().uuidString)")
        for path in ["repo/.git", "repo/ios", "repo/android", "outside"] { try makeFolder(path) }
        try "name: app\n".write(to: repo.appendingPathComponent("pubspec.yaml"), atomically: true, encoding: .utf8)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: work)
    }

    private func makeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(
            at: work.appendingPathComponent(path), withIntermediateDirectories: true)
    }

    private func link(_ path: String, to target: URL) throws {
        try FileManager.default.createSymbolicLink(at: repo.appendingPathComponent(path), withDestinationURL: target)
    }

    @discardableResult
    private func scaffold(_ folder: String = ".", ci: CISystem = .github) throws -> MobileScaffoldReport {
        try MobileScaffold.run(
            in: repo.appendingPathComponent(folder).standardizedFileURL, framework: .flutter, ci: ci, force: false,
            dryRun: false)
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: - Links in the checkout

    func testAFolderLinkedOutOfTheRepositoryIsNotWrittenThrough() throws {
        try link("ios/fastlane", to: outside)
        XCTAssertThrowsError(try scaffold()) { error in
            guard case .cannotWrite(_, let reason) = error as? MobileScaffoldError else { return XCTFail("\(error)") }
            XCTAssertTrue(reason.contains("outside the repository"), reason)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: outside.path), [])
    }

    func testAWorkflowFolderLinkedOutOfTheRepositoryIsNotWrittenThrough() throws {
        try link(".github", to: outside)
        XCTAssertThrowsError(try scaffold())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: outside.path), [])
    }

    func testAGemfileLinkedOutOfTheRepositoryIsNotAppendedTo() throws {
        let victim = outside.appendingPathComponent("zshrc")
        try "export A=1\n".write(to: victim, atomically: true, encoding: .utf8)
        try link("Gemfile", to: victim)
        XCTAssertThrowsError(try scaffold())
        XCTAssertEqual(try String(contentsOf: victim, encoding: .utf8), "export A=1\n")
    }

    func testALinkWithinTheRepositoryStillWorks() throws {
        try makeFolder("repo/shared")
        try link("ios/fastlane", to: repo.appendingPathComponent("shared"))
        try scaffold()
        XCTAssertTrue(FileManager.default.fileExists(atPath: repo.appendingPathComponent("shared/Fastfile").path))
    }

    // MARK: - The project folder's name

    func testAFolderNameThatWouldRunInThePipelineIsRefusedBeforeAnythingIsWritten() throws {
        for name in ["a$(touch x)", "a`x`", "a;x", "a\"b", "a'b", "a: b #c", "${{ github.token }}", "-x", "a\nb"] {
            for ci in CISystem.allCases {
                let folder = "apps/" + name
                try makeFolder("repo/\(folder)/ios")
                XCTAssertThrowsError(try scaffold(folder, ci: ci), "\(ci) \(name.debugDescription)") { error in
                    XCTAssertEqual(error as? MobileScaffoldError, .unsupportedPath(folder))
                }
                XCTAssertEqual(
                    try FileManager.default.contentsOfDirectory(atPath: repo.appendingPathComponent(folder).path),
                    ["ios"])
            }
        }
    }

    func testASpaceIsFineWhereNoShellReadsThePath() throws {
        try makeFolder("repo/my app/ios")
        XCTAssertThrowsError(try scaffold("my app", ci: .gitea))
        try scaffold("my app")
        let workflow = try XCTUnwrap(Yams.load(yaml: text(".github/workflows/mobile-release.yml")) as? [String: Any])
        let ios = try XCTUnwrap((workflow["jobs"] as? [String: Any])?["ios"] as? [String: Any])
        let run = (ios["defaults"] as? [String: Any])?["run"] as? [String: Any]
        XCTAssertEqual(run?["working-directory"] as? String, "my app/ios")
    }

    // MARK: - The workflow's own credentials

    func testGeneratedWorkflowsHoldAReadOnlyTokenAndDoNotLeaveItOnDisk() throws {
        for ci in [CISystem.github, .gitea, .forgejo] {
            let path = try XCTUnwrap(scaffold(ci: ci).pipelinePath)
            let workflow = try XCTUnwrap(Yams.load(yaml: text(path)) as? [String: Any])
            XCTAssertEqual(workflow["permissions"] as? [String: String], ["contents": "read"], "\(ci)")
            let jobs = try XCTUnwrap(workflow["jobs"] as? [String: [String: Any]])
            for (name, job) in jobs {
                let steps = try XCTUnwrap(job["steps"] as? [[String: Any]])
                let checkout = try XCTUnwrap(
                    steps.first { ($0["uses"] as? String)?.contains("actions/checkout@") == true })
                let keeps = (checkout["with"] as? [String: Any])?["persist-credentials"] as? Bool
                XCTAssertEqual(keeps, false, "\(ci) \(name)")
            }
        }
    }

    func testDecodedKeysAreWrittenForTheOwnerOnlyAndTheKeychainIsRemovedAfterAKilledLane() throws {
        try scaffold()
        let workflow = try text(".github/workflows/mobile-release.yml")
        XCTAssertEqual(workflow.components(separatedBy: "          umask 077\n").count - 1, 2, workflow)
        let last = try XCTUnwrap(workflow.components(separatedBy: "Remove API key and signing keychain").last)
        XCTAssertTrue(last.contains("if: always()") && last.contains("security delete-keychain \"$keychain\""), last)
    }

    // MARK: - The lanes, run by Ruby with fastlane's actions replaced by recorders

    /// Enough of fastlane's language to load a Fastfile and run one lane. Actions print what they were given.
    private static let fastlane = #"""
        $lanes = {}
        module UI
          def self.user_error!(text) raise(text) end
          def self.method_missing(name, *args) puts("ui #{name}") end
        end
        def default_platform(*) end
        def desc(*) end
        def platform(*) yield end
        def before_all; $before = proc { yield } end
        def lane(name, &body) $lanes[name] = body end
        def app_store_connect_api_key(*) {} end
        def match(**) puts("match default=#{$default} keychain=#{ENV['MATCH_KEYCHAIN_NAME']}") end
        def keychain(name) File.join(Dir.home, "Library/Keychains", "#{name}-db") end
        def setup_ci(keychain_name: "fastlane_tmp_keychain", set_default_keychain: true, **)
          $default = set_default_keychain
          ENV["MATCH_KEYCHAIN_NAME"] = keychain_name
          ENV["MATCH_KEYCHAIN_PASSWORD"] = ""
          File.write(keychain(keychain_name), "certificate")
        end
        def delete_keychain(name:) File.delete(keychain(name)) end
        def build_app(*) raise("build failed") if ENV["FAIL_BUILD"] end
        def upload_to_testflight(*) puts("uploaded") end
        def gradle(options)
          puts("arguments #{options[:properties].keys.sort.join(',')}")
          system("/bin/sh", "-c", "/usr/bin/env | grep '^ORG_GRADLE_PROJECT_'")
        end
        load ARGV[0]
        $before&.call
        begin
          $lanes.fetch(ARGV[1].to_sym).call
        rescue StandardError => e
          puts("lane failed: #{e.message}")
        end
        puts("after #{ENV.keys.grep(/MATCH_KEYCHAIN|ORG_GRADLE/).sort.join(',')}")
        """#

    private func runLane(_ lane: String, platform: String, _ environment: [String: String]) async throws -> String {
        let ruby = "/usr/bin/ruby"
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: ruby), "no \(ruby) to run the lane with")
        try scaffold()
        try makeFolder("home/Library/Keychains")
        let harness = work.appendingPathComponent("harness.rb")
        try Self.fastlane.write(to: harness, atomically: true, encoding: .utf8)
        let variables = environment.merging(["HOME": work.appendingPathComponent("home").path]) { $1 }
        let result = try await Shell().run(
            ["/usr/bin/env"] + variables.map { "\($0.key)=\($0.value)" }.sorted()
                + [ruby, harness.path, repo.appendingPathComponent("\(platform)/fastlane/Fastfile").path, lane],
            cwd: nil, timeout: 60)
        XCTAssertTrue(result.succeeded, result.stdout + result.stderr)
        return result.stdout
    }

    private func keychains() throws -> [String] {
        try FileManager.default.contentsOfDirectory(
            atPath: work.appendingPathComponent("home/Library/Keychains").path)
    }

    private let iosSecrets = [
        "ASC_KEY_ID": "k", "ASC_ISSUER_ID": "i", "ASC_KEY_FILEPATH": "/dev/null", "APP_IDENTIFIER": "a",
        "APPLE_TEAM_ID": "t", "MATCH_GIT_URL": "u", "MATCH_PASSWORD": "p", "CI": "true",
    ]

    func testTheSigningKeychainIsDeletedWhetherOrNotTheLaneWorks() async throws {
        for extra in [[:], ["FAIL_BUILD": "1"]] {
            let output = try await runLane("beta", platform: "ios", iosSecrets.merging(extra) { $1 })
            XCTAssertTrue(output.contains("match default=false keychain=kinhin-mobile-"), output)
            XCTAssertTrue(output.contains(extra.isEmpty ? "uploaded" : "lane failed: build failed"), output)
            XCTAssertEqual(try keychains(), [], "the certificate outlived the lane")
            XCTAssertTrue(output.hasSuffix("after \n"), output)
        }
    }

    func testAKeychainTheUserNamedIsUsedAndKept() async throws {
        let output = try await runLane(
            "beta", platform: "ios", iosSecrets.merging(["MATCH_KEYCHAIN_NAME": "mine"]) { $1 })
        XCTAssertTrue(output.contains("keychain=mine"), output)
        XCTAssertTrue(output.hasSuffix("after MATCH_KEYCHAIN_NAME\n"), output)
    }

    func testSigningPasswordsAreNotGradleArguments() async throws {
        let output = try await runLane(
            "build", platform: "android",
            [
                "ANDROID_KEYSTORE_PATH": "/dev/null", "ANDROID_KEYSTORE_PASSWORD": "DECOY-STORE",
                "ANDROID_KEY_ALIAS": "upload", "ANDROID_KEY_PASSWORD": "DECOY-KEY",
            ])
        if output.contains("ui important") { throw XCTSkip("this /bin/sh drops variables with dots") }
        XCTAssertTrue(
            output.contains("arguments android.injected.signing.key.alias,android.injected.signing.store.file\n"),
            output)
        XCTAssertTrue(
            output.contains("ORG_GRADLE_PROJECT_android.injected.signing.store.password=DECOY-STORE\n"), output)
        XCTAssertTrue(output.contains("ORG_GRADLE_PROJECT_android.injected.signing.key.password=DECOY-KEY\n"), output)
        XCTAssertTrue(output.hasSuffix("after \n"), output)
    }
}
