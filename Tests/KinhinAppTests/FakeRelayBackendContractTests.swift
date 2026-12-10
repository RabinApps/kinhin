import Foundation
import Synchronization
import XCTest

@testable import KinhinKit
@testable import kinhin_app

/// Pins `FakeRelayBackend` to `RelayService.live` on everything the fake answers without a relay: the accounts in
/// config.yaml, saving and removing one with its token, and refusing an address that is not a relay. The live
/// service runs against a scratch config and an in-memory token store.
@MainActor
final class FakeRelayBackendContractTests: XCTestCase {
    private func live() -> RelayService {
        let tokens = Mutex([String: String]())
        let config = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-relay-contract-\(UUID().uuidString).yaml")
        // A config with no accounts: the live editor adds to an existing file.
        FileManager.default.createFile(atPath: config.path, contents: Data("labels: [a]\n".utf8))
        addTeardownBlock { try? FileManager.default.removeItem(at: config) }  // best-effort scratch cleanup
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-relay-contract-cache-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: cache) }  // best-effort scratch cleanup
        return RelayService.live(
            configURL: config, loadToken: { name in tokens.withLock { $0[name] } },
            saveToken: { name, token in tokens.withLock { $0[name] = token } },
            deleteToken: { name in _ = tokens.withLock { $0.removeValue(forKey: name) } },
            cache: RelayRepoCache(root: cache), containerBinary: "/nonexistent/container")
    }

    private func script(_ service: RelayService) async throws -> [String] {
        var seen: [String] = []
        func snapshot(_ label: String) throws {
            let accounts = try service.accounts()
            let tokens = try accounts.map { try service.token($0) ?? "-" }
            seen.append("\(label): \(accounts.map { "\($0.name)=\($0.scope)@\($0.instance ?? "hosted")" }) \(tokens)")
        }
        try snapshot("start")
        try await service.save(AccountConfig(name: "relay", forge: .kinhinRelay, scope: "m_1"), "kmt_1")
        try snapshot("saved")
        try await service.save(
            AccountConfig(name: "relay", forge: .kinhinRelay, scope: "m_2", instance: "https://relay.example.com"),
            "kmt_2")
        try snapshot("signed in again")
        try service.remove(AccountConfig(name: "relay", forge: .kinhinRelay, scope: "m_2"))
        try snapshot("removed")
        seen.append("probe: \(await service.probe("not a url")) \(await service.probe("http://relay.example.com"))")
        _ = await service.clearCaches()
        seen.append("cleared: \(service.cacheUsage().repos) repos, \(service.cacheUsage().bytes) bytes")
        return seen
    }

    func testTheFakeKeepsAccountsAndTokensLikeTheLiveService() async throws {
        let expected = [
            "start: [] []",
            "saved: [\"relay=m_1@hosted\"] [\"kmt_1\"]",
            "signed in again: [\"relay=m_2@https://relay.example.com\"] [\"kmt_2\"]",
            "removed: [] []",
            "probe: false false",
            "cleared: 0 repos, 0 bytes",
        ]
        let live = try await script(live())
        let fake = try await script(FakeRelayBackend().service)
        XCTAssertEqual(live, expected)
        XCTAssertEqual(fake, expected)
    }
}
