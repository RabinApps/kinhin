// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "kinhin",
    // The app's String Catalog (Resources/Localizable.xcstrings) is authored in English.
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .executable(name: "kinhin", targets: ["kinhin"]),
        .library(name: "KinhinKit", targets: ["KinhinKit"]),
    ],
    dependencies: [
        // YAML parsing for the config file.
        .package(url: "https://github.com/jpsim/Yams.git", from: "6.2.2"),
        // OpenTelemetry (opt-in metrics, traces and logs over OTLP, local Prometheus endpoint). The SDK and
        // the OTLP/Prometheus exporters are pinned exactly: metrics and logs are still maturing upstream.
        .package(url: "https://github.com/open-telemetry/opentelemetry-swift-core.git", exact: "2.6.1"),
        .package(url: "https://github.com/open-telemetry/opentelemetry-swift.git", exact: "2.6.0"),
        // The gRPC channel the OTLP gRPC exporters take (same pin as opentelemetry-swift's own).
        .package(url: "https://github.com/grpc/grpc-swift.git", exact: "1.27.6"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.80.0"),
        // CryptoKit's API where CryptoKit does not exist (Linux).
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.0.0"),
    ],
    targets: [
        // `swift package --disable-sandbox dev`: runs scripts/dev-run.sh.
        .plugin(
            name: "Dev",
            capability: .command(
                intent: .custom(verb: "dev", description: "Build, sign and run the debug menu bar app"),
                permissions: []
            ),
            path: "Plugins/Dev"
        ),
        // `sandbox_check` and `csops`, which Swift cannot call. Stubs off macOS.
        .target(name: "CKinhinSandbox", path: "Sources/CKinhinSandbox"),
        // Shared engine library (no UI).
        .target(
            name: "KinhinKit",
            dependencies: [
                "CKinhinSandbox",
                .product(name: "Yams", package: "Yams"),
                .product(name: "OpenTelemetryApi", package: "opentelemetry-swift-core"),
                .product(name: "OpenTelemetrySdk", package: "opentelemetry-swift-core"),
                .product(name: "OpenTelemetryProtocolExporter", package: "opentelemetry-swift"),
                .product(name: "OpenTelemetryProtocolExporterHTTP", package: "opentelemetry-swift"),
                .product(name: "PrometheusExporter", package: "opentelemetry-swift"),
                .product(name: "PersistenceExporter", package: "opentelemetry-swift"),
                .product(name: "GRPC", package: "grpc-swift"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux])),
            ],
            path: "Sources/KinhinKit",
            // The guest firewall's sources, compiled into the binary (GuestFirewallImages writes them out to build
            // the images). `Runtimes/GuestFirewall/firewall` is a symlink to `firewall/`, so there is no copy to keep
            // in step, and Dependabot's bumps of that module need nothing else.
            resources: ["Dockerfile", "go.mod", "go.sum", "main.go"].map {
                .embedInCode("Runtimes/GuestFirewall/firewall/\($0)")
            } + [.embedInCode("Images/RunnerBootstrap/Netgate.pl")]
        ),
        // Headless CLI.
        .executableTarget(
            name: "kinhin",
            dependencies: ["KinhinKit"],
            path: "Sources/kinhin"
        ),
        // Doubles shared by all three test targets (fake shells, tart, forges).
        // Depends on KinhinKit via @testable, so it is built for testing only;
        // release scripts build products explicitly (`--product`).
        .target(
            name: "KinhinTestSupport",
            dependencies: [
                "KinhinKit", "CTestSandbox", .target(name: "CLinuxTestWake", condition: .when(platforms: [.linux])),
            ],
            path: "Tests/KinhinTestSupport"
        ),
        // Points every test process at a private support folder and Tart home. See sandbox.c.
        .target(name: "CTestSandbox", path: "Tests/CTestSandbox"),
        // Empty off Linux. See wake.c.
        .target(name: "CLinuxTestWake", path: "Tests/CLinuxTestWake"),
        .testTarget(
            name: "KinhinKitTests",
            dependencies: [
                "KinhinKit", "KinhinTestSupport",
                // The update tests sign their own file lists.
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux])),
            ],
            path: "Tests/KinhinKitTests"
        ),
       // Executable targets are importable from tests when their entry
        // point is declared with @main (not a main.swift file).
        .testTarget(
            name: "KinhinCLITests",
            dependencies: ["kinhin", "KinhinTestSupport"],
            path: "Tests/KinhinCLITests"
        ),
    ],
    // Strict concurrency on: every mutable field is Mutex-guarded or an
    // immutable Sendable collaborator, so the compiler verifies isolation.
    swiftLanguageModes: [.v6]
)

// Foundation cannot compress on Linux; gzip goes through the system zlib.
#if os(Linux)
package.targets += [.systemLibrary(name: "CZlib", path: "Sources/CZlib")]
package.targets.first { $0.name == "KinhinKit" }?.dependencies.append("CZlib")
// macOS has a SQLite3 module; Linux builds need libsqlite3-dev. Its archive is linked in by name, so the released
// binary does not need libsqlite3 on the user's machine.
package.targets += [.systemLibrary(name: "CSQLite", path: "Sources/CSQLite")]
package.targets.first { $0.name == "KinhinKit" }?.dependencies.append("CSQLite")
package.targets.first { $0.name == "KinhinKit" }?.linkerSettings = [
    .linkedLibrary(":libsqlite3.a"), .linkedLibrary("m"),
]
#endif

// The menu bar app, its tests and Sparkle exist only on macOS; Linux builds the engine and CLI.
#if os(macOS)
package.products += [
    .executable(name: "kinhin-app", targets: ["kinhin-app"]),
    .executable(name: "kinhin-macos-helper", targets: ["kinhin-macos-helper"]),
]
package.dependencies += [
    // Self-updater for the menu bar app (download, EdDSA check, in-place install, relaunch).
    .package(url: "https://github.com/sparkle-project/Sparkle.git", from: "2.10.0"),
]
package.targets += [
        // What only Apple's calls can do, for the Rust engine (docs/plans/rust-flutter/09-macos-helper.md). Without
        // KinhinKit, so that it stays small.
        .executableTarget(
            name: "kinhin-macos-helper",
            dependencies: ["CKinhinSandbox"],
            path: "Sources/kinhin-macos-helper"
        ),
        .testTarget(
            name: "KinhinMacosHelperTests",
            dependencies: ["kinhin-macos-helper"],
            path: "Tests/KinhinMacosHelperTests"
        ),
        // Menu bar application.
        .executableTarget(
            name: "kinhin-app",
            dependencies: [
                "KinhinKit",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            path: "Sources/kinhin-app",
            // Forge brand marks and the String Catalog; scripts/build-app.sh
            // copies the resulting bundle into the .app (see ForgeIcon) and
            // hoists its *.lproj folders into the app's own Resources so
            // `Bundle.main` resolves localized strings.
            resources: [
                .copy("Resources/ForgeIcons"),
                .process("Resources/Localizable.xcstrings"),
            ]
        ),
        .testTarget(
            name: "KinhinAppTests",
            dependencies: ["kinhin-app", "KinhinTestSupport"],
            path: "Tests/KinhinAppTests",
            // The test bundle loads Sparkle through kinhin-app. Its @rpath entries do not reach the
            // artifact (SwiftPM copies the framework only for some products; Swift 6.3 on CI does not
            // copy it next to the test products), so the test binary gets the xcframework slice directly.
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-rpath", "-Xlinker",
                    "\(Context.packageDirectory)/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64",
                ])
            ]
        ),
]
#endif
