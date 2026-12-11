import XCTest

@testable import KinhinKit

#if DEBUG
    /// Task secrets follow the debug environment token source, so a sandboxed run of the binary never reads the
    /// login Keychain.
    final class TaskSecretsEnvTests: XCTestCase {
        override func setUp() {
            super.setUp()
            KeychainTokenStore.resetEnvironmentModeForTesting()
        }

        override func tearDown() {
            KeychainTokenStore.resetEnvironmentModeForTesting()
            super.tearDown()
        }

        func testTheEnvironmentModeReadsAndSavesWithoutTheKeychain() throws {
            // A unique name: if a bug ever reached the Keychain it would find nothing real.
            let item = "envtest-\(UUID().uuidString.prefix(8))"
            let variable = KeychainTokenStore.environmentVariableName(for: "task-\(item)")
            KeychainTokenStore.environmentProvider = { ["KINHIN_TOKEN_STORE": "env", variable: "from-env"] }
            XCTAssertEqual(try KeychainTaskSecrets().secret(item: item), "from-env")
            XCTAssertNil(try KeychainTaskSecrets().secret(item: "\(item)-other"))
            try KeychainTaskSecrets.save("from-session", item: item)
            XCTAssertEqual(try KeychainTaskSecrets().secret(item: item), "from-session")
        }
    }
#endif
