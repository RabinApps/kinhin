import Foundation

// FleetEngine — instances whose runner stays on this Mac and gets a fresh VM per step (`OutsideRunner`).
extension FleetEngine {
    var tartRuntime: TartRuntime? { runtimesByRuntime[.tart] as? TartRuntime }

    /// Whether a new instance of `runtime` for `account` keeps its runner on this host: `strict` serves the account's
    /// front end in some environment of that runtime (a Tart VM; an Apple container; a Docker container, on a Linux
    /// host only, once that is live-tested).
    func keepsRunnerOutside(runtime: RuntimeID, account: String?) -> Bool {
        guard config.needsOutsideRunner(account: account), let account,
            let frontEnd = config.accounts.first(where: { $0.name == account })?.forge.stepFrontEnd
        else { return false }
        if runtime == .docker, isMacOSHost { return false }
        return servedPairings.contains { $0.frontEnd == frontEnd && $0.environment.runtime == runtime }
    }

    /// What one instance registers with.
    struct RegistrationMaterial {
        let token: String
        let runnerTokens: [String: String]
        let runnerCount: Int
        let labels: [String]?
    }

    /// Registers the instance's runners: a script the runtime runs inside it, or the helper of an outside runner, which
    /// gets the credential directly.
    func register(
        id: String, ip: String?, on runtime: any Runtime, forge: any Forge, route: RepoRoute,
        with material: RegistrationMaterial
    ) async throws -> ShellResult {
        if route.outsideRunner, let host = runtime as? any OutsideRunnerHost {
            return try await timed(.registration, id: id) {
                for (name, bundle) in material.runnerTokens.sorted(by: { $0.key < $1.key }) {
                    // Atlassian's runner may print the OAuth secret alone, which the whole bundle does not mask.
                    if let secret = bundle.split(separator: "|").last {
                        LogRedactor.registerRegistrationSecret(String(secret))
                    }
                    try await host.startOutsideRunner(id: id, runner: name, bundle: bundle)
                }
                return ShellResult(exitCode: 0, stdout: "", stderr: "")
            }
        }
        let script = try await runtime.registrationScript(
            forge: forge, token: material.token, runnerTokens: material.runnerTokens, name: id,
            runnerCount: material.runnerCount, route: route, labels: material.labels)
        return try await timed(.registration, id: id) {
            try await runtime.execRegistration(id, ip: ip, script, timeout: 600)
        }
    }

    /// What `record`'s runners logged about their jobs; nil when there is nothing to read.
    func readGuestJobs(of record: VMRecord, forge: any ForgeWithGuestJobs) async throws -> GuestJobs? {
        let runners = Self.runnerNames(for: record.id, count: runnerCount(of: record.id))
        if record.outsideRunner == true {
            // Read here, as a file: no guest script runs on this Mac.
            guard let host = runtime(for: record) as? any OutsideRunnerHost, let runner = runners.first,
                let log = try host.outsideRunnerLog(id: record.id, runner: runner)
            else { return nil }
            return forge.guestJobs(fromLog: log, timeZone: .current)
        }
        let result = try await runtime(for: record).execRegistration(
            record.id, ip: record.ip, forge.guestJobsScript(runners: runners), timeout: 30)
        return result.succeeded ? forge.guestJobs(from: result.stdout) : nil
    }

    /// Whether `record`, which keeps its runner outside, may serve `account`: only the one it was built for, whose
    /// credential its helper holds, and only while that is a Bitbucket account.
    func servesOutside(_ record: VMRecord, account: String?) -> Bool {
        guard let account, account == record.platform else { return false }
        return config.accounts.contains { $0.name == account && $0.forge == .bitbucket }
    }

    /// The disk idle outside instances still need: the next step clones a VM, which no free-space figure shows yet.
    func unclonedOutsideDiskGB(listed: [TartVM]) -> Int {
        let present = Set(listed.map(\.name))
        return store.all.filter {
            $0.outsideRunner == true && ($0.runtimeID ?? .tart) == .tart && $0.phase.isActive
                && !present.contains($0.id)
        }
        .reduce(0) { total, record in
            let slot = ScalePlan.Slot(account: record.platform ?? "", runtime: .tart, image: record.image)
            return total + diskPerInstanceGB(slot, listed: listed)
        }
    }
}
