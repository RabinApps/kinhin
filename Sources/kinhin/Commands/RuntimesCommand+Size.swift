import Foundation
import KinhinKit

// `kinhin runtimes size`: show or change the CPUs and memory of each runtime's instances.
//
//     kinhin runtimes size
//     kinhin runtimes size tart --cpu 6 --memory 12
//     kinhin runtimes size appleContainer --pool big --cpu 8 --memory 16
extension RuntimesCommand {
    static let sizeUsage =
        "usage: kinhin runtimes size [<tart|appleContainer|docker> [--pool <name>] [--cpu <n>] [--memory <GB>]]"

    /// Receives the arguments after `runtimes size`.
    static func size(
        _ args: [String], configURL: URL = Paths.config, host: HostFacts = .current(), notifyDaemon: Bool = true
    ) throws {
        var runtimeName: String?
        var pool: String?
        var change = SizingConfigEditor.Change()
        var json = false
        var rest = args[...]
        while let arg = rest.popFirst() {
            switch arg {
            case "--json": json = true
            case "--pool", "--cpu", "--memory":
                guard let value = rest.popFirst() else { throw RouteError.usage("\(arg) needs a value") }
                if arg == "--pool" {
                    pool = value
                    continue
                }
                guard let number = Int(value) else { throw RouteError.usage("\(arg) takes a whole number") }
                if arg == "--cpu" { change.cpus = number } else { change.memoryGB = number }
            default:
                guard runtimeName == nil, !arg.hasPrefix("-") else { throw RouteError.usage(sizeUsage) }
                runtimeName = arg
            }
        }
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            throw RouteError.usage("no config at \(configURL.path) — run: kinhin config init")
        }
        guard let runtimeName else {
            guard pool == nil, change == .init() else { throw RouteError.usage(sizeUsage) }
            try printSizes(try ConfigLoader.load(from: configURL, host: host), json: json)
            return
        }
        guard let runtime = RuntimeID(rawValue: runtimeName) else {
            throw RouteError.usage("unknown runtime '\(runtimeName)' — expected tart, appleContainer or docker")
        }
        do {
            try SizingConfigEditor.apply(change, runtime: runtime, pool: pool, to: configURL, host: host)
        } catch let error as ConfigEditError {
            throw RouteError.usage(error.errorDescription ?? "config update rejected")
        }
        if json {
            let rows = sizes(of: try ConfigLoader.load(from: configURL))
            let row = rows.first { $0.runtime == runtime.rawValue && $0.pool == pool }
            print(String(decoding: try CLIJSON.data(row), as: UTF8.self))
            if notifyDaemon { reloadDaemon(quiet: true) }
            return
        }
        let target = pool.map { "\(runtime.rawValue) pool \($0)" } ?? runtime.rawValue
        let values = [change.cpus.map { "\($0) CPUs" }, change.memoryGB.map { "\($0) GB" }].compactMap { $0 }
        print("✓ \(target): \(values.joined(separator: ", "))")
        print("  running instances keep their size; new ones use this one")

        if notifyDaemon { reloadDaemon(quiet: false) }
    }

    /// Asks a running daemon to reload; `quiet` keeps stdout to the command's own output.
    private static func reloadDaemon(quiet: Bool) {
        guard RPCClient.isDaemonAlive() else { return }
        do {
            try RPCClient().reloadConfig()
            if !quiet { print("  daemon notified — config reloaded") }
        } catch {
            printError("warning: saved, but the daemon did not accept the reload — \(error.localizedDescription)")
        }
    }

    struct SizeJSON: Codable, Equatable {
        let runtime: String
        let pool: String?
        let cpus: Int
        let memoryGB: Int
    }

    /// One row per size in use: Tart, each Apple container pool (or the single one) and Docker.
    static func sizes(of config: KinhinConfig) -> [SizeJSON] {
        var rows: [SizeJSON] = []
        if config.tartEnabled {
            rows.append(.init(runtime: "tart", pool: nil, cpus: config.vm.cpuCount, memoryGB: config.vm.memoryGB))
        }
        if let container = config.container {
            if container.pools.isEmpty {
                rows.append(
                    .init(runtime: "appleContainer", pool: nil, cpus: container.cpus, memoryGB: container.memoryGB))
            }
            rows += container.pools.map {
                .init(runtime: "appleContainer", pool: $0.name, cpus: $0.cpus, memoryGB: $0.memoryGB)
            }
        }
        if let docker = config.docker {
            rows.append(.init(runtime: "docker", pool: nil, cpus: docker.cpus, memoryGB: docker.memoryGB))
        }
        return rows
    }

    private static func printSizes(_ config: KinhinConfig, json: Bool) throws {
        let rows = sizes(of: config)
        if json {
            print(String(decoding: try CLIJSON.data(rows), as: UTF8.self))
            return
        }
        for row in rows {
            let name = row.pool.map { "\(row.runtime) (\($0))" } ?? row.runtime
            print(
                "  \(name.padding(toLength: 32, withPad: " ", startingAt: 0)) \(row.cpus) CPUs, \(row.memoryGB) GB")
        }
    }
}
