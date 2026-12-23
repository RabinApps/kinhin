import Foundation

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// Removes what ended runs left on hosted forges, from their ledgers. See `RemoteLedger`.
public enum RemoteCleanup {
    /// Whether nothing is left. What could not be removed stays in this process's ledger, for the next sweep.
    public static func run(everything: Bool) async -> Bool {
        var entries: Set<RemoteLedger.Entry> = []
        for ledger in await RemoteLedger.abandoned() {
            for entry in ledger.all {
                for found in expand(entry) {
                    entries.insert(found)
                    RemoteLedger.shared.record(found)
                }
                ledger.forget(entry)
            }
        }
        if everything, !AzureDevOpsFixture.isConfigured {
            print("e2e-cleanup: --remote-all covers Azure DevOps only; set KINHIN_E2E_AZURE_*")
        }
        var clean = true
        for kind in ForgeKind.allCases where kind.isHosted {
            let mine = entries.filter { $0.forge == kind.rawValue }
            let all = everything && kind == .azuredevops && kind.isConfigured
            guard !mine.isEmpty || all else { continue }
            guard kind.isConfigured, let fixture = make(kind) else {
                print(
                    "e2e-cleanup: \(mine.count) thing(s) left on \(kind): set its KINHIN_E2E_* variables and sweep again"
                )
                clean = false
                continue
            }
            let known = mine.filter { $0.scope == fixture.remoteScope }
            for scope in Set(mine.subtracting(known).map(\.scope)) {
                print("e2e-cleanup: things left on \(kind) in \(scope), which is not the one configured now")
                clean = false
            }
            guard !known.isEmpty || all else { continue }
            if await !remove(known, with: fixture, everything: all) { clean = false }
        }
        return clean
    }

    /// A lane's sandbox stands for the runners its daemon registered: its log names them.
    private static func expand(_ entry: RemoteLedger.Entry) -> [RemoteLedger.Entry] {
        guard entry.kind == "sandbox" else { return [entry] }
        let log = URL(fileURLWithPath: entry.value).appendingPathComponent("logs/kinhin.log")
        return Instances.named(in: (try? String(contentsOf: log, encoding: .utf8)) ?? "").map {
            RemoteLedger.Entry(forge: entry.forge, scope: entry.scope, kind: "runner", value: $0)
        }
    }

    private static func make(_ kind: ForgeKind) -> (any RemoteFixture)? {
        switch kind {
        case .github: return try? GitHubFixture()
        case .buildkite: return try? BuildkiteFixture()
        case .bitbucket: return try? BitbucketFixture()
        case .azuredevops: return try? AzureDevOpsFixture()
        case .gitea, .forgejo, .gitlab: return nil
        }
    }

    private static func remove(
        _ entries: Set<RemoteLedger.Entry>, with fixture: any RemoteFixture, everything: Bool
    ) async -> Bool {
        let forge = fixture.remoteForge
        do {
            try await fixture.start()
            for entry in entries { await fixture.adopt(entry) }
            if everything { try await (fixture as? AzureDevOpsFixture)?.adoptEverythingOfTheSuite() }
            // All that can go now goes before a second Ctrl-C can stop this.
            await fixture.setPatience(0)
            do {
                try await fixture.stop()
            } catch {
                signal(SIGINT, SIG_DFL)
                print("e2e-cleanup: \(error)")
                print(
                    "e2e-cleanup: waiting up to 6 minutes for \(forge) to let go of it. Ctrl-C leaves it to the next run."
                )
                await fixture.setPatience(360)
                try await fixture.stop()
            }
            for entry in entries { RemoteLedger.shared.forget(entry) }
            print("e2e-cleanup: \(forge) is clean")
            return true
        } catch {
            print("e2e-cleanup: \(forge) still has leftovers; the next run tries again: \(error)")
            return false
        }
    }
}
