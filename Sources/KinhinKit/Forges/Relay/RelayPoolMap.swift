import Foundation

// MARK: - Pools ↔ Relay pools

/// One kinhin pool as Relay sees it: jobs it can take now and its instance shape.
struct RelayPoolFacts: Sendable, Equatable {
    /// Job slots right now (0 for a pool that is full or disabled).
    var slots: Int
    var cpus: Int
    var memoryMB: Int
}

/// What the fleet offers Kinhin Relay, read fresh on each Connect and Status.
struct RelayFleetFacts: Sendable, Equatable {
    var pools: [RuntimeID: RelayPoolFacts]
    /// The actions/runner version jobs run on.
    var runnerVersion: String
    /// Free and total space on the disk instances live on, in MB.
    var disk: RelayStatus.Disk?

    init(pools: [RuntimeID: RelayPoolFacts], runnerVersion: String, disk: RelayStatus.Disk? = nil) {
        self.pools = pools
        self.runnerVersion = runnerVersion
        self.disk = disk
    }
}

/// The one place Relay's pools map onto kinhin's runtimes.
///
/// Each kinhin pool (one per runtime) is offered as one Relay pool whose id is
/// the runtime's name (`tart`, `appleContainer`, `docker`, `host`), so a run's
/// `poolId` names the runtime it goes to. Tart and the host run macOS; Apple
/// containers and Docker run Linux. Relay routes jobs only to the first two
/// pools for now: `pools[0]` as the machine's own place and `pools[1]` as its
/// VM place, whatever their OS. So the pools go in the order kinhin most wants
/// Relay jobs in: the Tart macOS VM, then a Linux VM (Apple container, else
/// Docker), and the host last. Every pool is still sent, with real labels, for
/// when Relay routes by label over all of them.
enum RelayPoolMap {
    static let linuxRuntimes: Set<RuntimeID> = [.appleContainer, .docker]
    /// The order pools are listed in Connect: most wanted first. Only the first two get jobs until label routing.
    static let order: [RuntimeID] = [.tart, .appleContainer, .docker, .host]

    static func os(of runtime: RuntimeID) -> RelayOS {
        linuxRuntimes.contains(runtime) ? .linux : .macos
    }

    /// This Mac's architecture, as the protocol spells it.
    static var hostArch: RelayArch {
        #if arch(arm64)
            return .arm64
        #else
            return .x64
        #endif
    }

    static func poolID(of runtime: RuntimeID) -> String { runtime.rawValue }

    /// The runtime a run's pool names, or nil when this fleet has no such pool.
    static func runtime(forPool poolID: String, in facts: RelayFleetFacts) -> RuntimeID? {
        RuntimeID(rawValue: poolID).flatMap { facts.pools[$0] == nil ? nil : $0 }
    }

    /// Labels matched against a job's `machine` input.
    static func labels(of runtime: RuntimeID) -> [String] {
        ["self-hosted", os(of: runtime).rawValue, hostArch.rawValue, "kinhin-\(runtime.rawValue)"]
    }

    /// Every pool, in a stable order. A pool whose caps are spent still offers
    /// one slot, and turns extra runs down as busy.
    static func pools(_ facts: RelayFleetFacts) -> [RelayPool] {
        order.compactMap { runtime in
            guard let pool = facts.pools[runtime] else { return nil }
            return RelayPool(
                id: poolID(of: runtime), os: os(of: runtime), arch: hostArch, labels: labels(of: runtime),
                slots: max(1, pool.slots),
                vm: RelayPool.VM(cpus: pool.cpus, memoryGb: max(1, pool.memoryMB / 1024)))
        }
    }

    /// The Connect request for a fleet with `facts`, or nil when it has no pool.
    static func connect(
        machineID: String, facts: RelayFleetFacts, kinhinVersion: String, device: RelayDevice? = RelayDevice.current
    ) -> RelayConnect? {
        let pools = pools(facts)
        guard !pools.isEmpty else { return nil }
        return RelayConnect(
            machineId: machineID, client: .init(version: kinhinVersion), runnerVersion: facts.runnerVersion,
            device: device, pools: pools)
    }

    /// Slots of one pool, as offered in Connect.
    static func slots(of runtime: RuntimeID, in facts: RelayFleetFacts) -> Int {
        max(1, facts.pools[runtime]?.slots ?? 0)
    }
}

extension RelayDevice {
    /// This Mac, read once: its model id (`Mac15,6`, `MacBookPro18,3`), cores, memory and macOS version.
    static let current: RelayDevice = {
        let info = ProcessInfo.processInfo
        let model = sysctlString("hw.model")
        // Apple silicon model ids (`Mac15,6`) no longer say laptop or desktop, so only the old and VM ones are read.
        let kind: Kind =
            switch model {
            case .some(let id) where id.hasPrefix("MacBook"): .laptop
            case .some(let id) where id.hasPrefix("VirtualMac"): .vm
            default: .unknown
            }
        let version = info.operatingSystemVersion
        return RelayDevice(
            kind: kind, modelId: model, cpuCores: info.activeProcessorCount,
            memoryMb: Int(info.physicalMemory / 1_048_576),
            osVersion: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)")
    }()

    private static func sysctlString(_ name: String) -> String? {
        #if canImport(Darwin)
            return darwinSysctlString(name)
        #else
            return nil
        #endif
    }

    #if canImport(Darwin)
        private static func darwinSysctlString(_ name: String) -> String? {
            var size = 0
            guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
            var buffer = [CChar](repeating: 0, count: size)
            guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
            let text = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            return text.isEmpty ? nil : text
        }
    #endif
}
