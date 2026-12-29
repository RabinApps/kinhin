import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class RecipeImageScanTests: XCTestCase {
    private func scan(_ files: [ImageArchive.File]) throws -> RecipeImageScan {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString)")
        try ImageArchive.layer(files).write(to: url)
        defer { bestEffort("tests", "removing a layer") { try FileManager.default.removeItem(at: url) } }
        var scan = RecipeImageScan()
        try scan.scan(layer: FileRange(try RandomAccessFile(url)), number: 1)
        return scan
    }

    func testApplesSoftwareIsFoundWhereverItIs() {
        for (path, found) in [
            ("root/sdk/iPhoneOS18.2.sdk/usr/lib/libobjc.tbd", "root/sdk/iPhoneOS18.2.sdk"),
            ("opt/MacOSX.sdk/", "opt/MacOSX.sdk"), ("tmp/MacOSX14.5.sdk.tar.xz", "tmp/MacOSX14.5.sdk.tar.xz"),
            ("x/iPhoneSimulator.platform/Info.plist", "x/iPhoneSimulator.platform"),
            ("x/XROS2.0.sdk/a", "x/XROS2.0.sdk"), ("opt/Xcode.app/Contents/x", "opt/Xcode.app"),
            ("opt/xcode-16.2.app/Contents/x", "opt/xcode-16.2.app"), ("root/Xcode_16.xip", "root/Xcode_16.xip"),
            (
                "root/.swiftpm/swift-sdks/darwin.artifactbundle/info.json",
                "root/.swiftpm/swift-sdks/darwin.artifactbundle"
            ),
            ("var/apple-sdk/apple-sdk.tar.gz", "var/apple-sdk/apple-sdk.tar.gz"),
            ("a/XcodeDefault.xctoolchain/usr/bin/swift", "a/XcodeDefault.xctoolchain"),
            ("a/Command_Line_Tools_for_Xcode_16.dmg", "a/Command_Line_Tools_for_Xcode_16.dmg"),
            ("usr/share/node_modules/x/MacOSX11.3.sdk/y", "usr/share/node_modules/x/MacOSX11.3.sdk"),
        ] {
            XCTAssertEqual(RecipeImageScan.appleSoftware(in: path), found, path)
        }
        for path in [
            "usr/share/dotnet/sdk-manifests/8.0.100/microsoft.net.sdk.macos/WorkloadManifest.json",
            "usr/lib/node_modules/npm/node_modules/node-gyp/gyp/pylib/gyp/xcode_emulation.py",
            "usr/share/cmake-3.28/Modules/Platform/Darwin.cmake", "opt/swift/usr/lib/swift/linux/libswiftCore.so",
            "root/.swiftpm/swift-sdks/swift-6.3_static-linux.artifactbundle/info.json",
            "usr/local/go/src/runtime/sys_darwin_arm64.s", "usr/share/doc/macosx.txt", "opt/ziplib/a.zip",
        ] {
            XCTAssertNil(RecipeImageScan.appleSoftware(in: path), path)
        }
    }

    // Built from parts, so that this file holds no text a secret scanner stops at.
    private let token = "ghp" + "_" + "R4nD0mLooking7Token8Value9Abcd0EfGh1"
    private let key = "-----BEGIN OPENSSH " + "PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAAABG5vbmU\n"

    func testCredentialsAreFoundAndNotShown() throws {
        let files: [ImageArchive.File] = [
            .init(path: "root/.ssh/id_ed25519", text: key),
            .init(path: "root/.npmrc", text: "//registry.npmjs.org/:_authToken=abc123def456\n"),
            .init(path: "home/admin/.netrc", text: "machine github.com login sam password hunter2hunter2\n"),
            .init(path: "root/.docker/config.json", text: #"{"auths":{"ghcr.io":{"auth":"c2FtOnNlY3JldA=="}}}"#),
            .init(path: "root/.git-credentials", text: "https://sam:s3cr3tvalue@github.com\n"),
            .init(path: "root/.aws/credentials", text: "[default]\naws_secret_access_key = abcdEFGH1234\n"),
            .init(path: "home/admin/ios/dist.p12", text: "x"), .init(path: "opt/keys/AuthKey_ABC.p8", text: "x"),
            .init(path: "etc/app/settings.conf", text: "a = 1\nupstream = \(token)\n"),
            .init(path: "opt/app/tls.key", text: "-----BEGIN " + "PRIVATE KEY-----\nMIIEvQIBADANBgkqhkiG9w0B\n"),
            .init(path: "srv/app/.env", text: "API_TOKEN=8f3b2c1d9e7a6f5b4c3d\n"),
        ]
        let found = try scan(files).secrets
        XCTAssertEqual(found.count, files.count, found.joined(separator: "\n"))
        for file in files {
            XCTAssertTrue(found.contains { $0.hasPrefix("/\(file.path): ") && $0.hasSuffix("(layer 1)") }, file.path)
        }
        XCTAssertFalse(found.joined().contains(token) || found.joined().contains("hunter2"))
    }

    func testSettingsAndPackagesAreNotCredentials() throws {
        let found = try scan([
            .init(path: "root/.npmrc", text: "//registry.npmjs.org/:_authToken=${NPM_TOKEN}\nfund=false\n"),
            .init(path: "root/.docker/config.json", text: #"{"auths":{},"credsStore":"pass"}"#),
            .init(path: "root/.netrc", text: "# machine example.com\n"),
            .init(path: "root/.ssh/id_ed25519.pub", text: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB sam\n"),
            .init(path: "home/admin/.android/debug.keystore", text: "x"),
            .init(path: "opt/runner/node_modules/pem/test.key", text: key),
            .init(path: "usr/share/doc/openssl/example.pem", text: key),
            .init(path: "usr/lib/python3/dist-packages/x.py", text: "t = '\(token)'"),
            .init(path: "etc/ssh/ssh_host_ed25519_key", text: key),
            .init(path: "opt/site/app.css", text: ".sk-loading-indicator-wrapper-large { }"),
            .init(
                path: "etc/pam.d/common-password", text: "password [success=1 default=ignore] pam_unix.so yescrypt\n"),
        ]).secrets
        XCTAssertEqual(found, [])
    }

    func testNamesFromTheImageAreMadeVisible() throws {
        let found = try scan([.init(path: "opt/a\u{1B}[2K\u{202E}.p12", text: "x")]).secrets
        XCTAssertEqual(found.count, 1)
        XCTAssertNil(found.joined().unicodeScalars.first { $0.value == 0x1B || $0.value == 0x202E }, "\(found)")
    }

    func testVariablesAndBuildStepsAreSearched() throws {
        let config = try JSONDecoder().decode(
            OCIImageConfig.self,
            from: ImageArchive.json([
                "config": [
                    "Env": ["PATH=/usr/bin", "NPM_TOKEN=8f3b2c1d9e7a6f5b4c3d", "TOKEN_FILE=/run/secrets/token"],
                    "Labels": ["note": token],
                ],
                "history": [
                    ["created_by": "RUN apt-get update"], ["created_by": "RUN curl -H 'x: \(token)' https://x"],
                ],
            ]))
        var scan = RecipeImageScan()
        scan.scan(config)
        XCTAssertEqual(scan.secrets.count, 3, "\(scan.secrets)")
        XCTAssertTrue(scan.secrets[0].hasPrefix("the variable NPM_TOKEN: "), scan.secrets[0])
        XCTAssertTrue(scan.secrets[1].hasPrefix("the label note: "), scan.secrets[1])
        XCTAssertTrue(scan.secrets[2].hasPrefix("build step 2: "), scan.secrets[2])
    }
}
