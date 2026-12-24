import Foundation
import Synchronization

@testable import KinhinKit

/// The Mac `install` changes, in memory: accounts, groups and files. `perform` has the effect the live steps have.
/// Pinned to the real reads by `FakeSandboxUserSystemContractTests`.
final class FakeSandboxUserSystem: SandboxUserSystem, Sendable {
    struct State: Sendable {
        var users: [String: SandboxAccountRecord] = [:]
        var groups: [String: UInt32] = [:]
        var members: [String: [String]] = [:]
        var takenIDs: Set<UInt32> = []
        var items: [String: SandboxFileItem] = [:]
        var contents: [String: Data] = [:]
        var performed: [SandboxInstallStep] = []
    }

    let state = Mutex(State())

    var performed: [SandboxInstallStep] { state.withLock { $0.performed } }

    func change(_ body: (inout State) -> Void) {
        state.withLock { body(&$0) }
    }

    func userRecord(_ name: String) throws -> SandboxAccountRecord? { state.withLock { $0.users[name] } }
    func groupID(_ name: String) throws -> UInt32? { state.withLock { $0.groups[name] } }
    func groupMembers(_ name: String) throws -> [String] { state.withLock { $0.members[name] ?? [] } }
    func isIDTaken(_ id: UInt32) -> Bool {
        state.withLock {
            $0.takenIDs.contains(id) || $0.users.values.contains { $0.uid == id } || $0.groups.values.contains(id)
        }
    }
    func item(at path: String) -> SandboxFileItem? { state.withLock { $0.items[path] } }
    func entries(of directory: String) -> [String] {
        state.withLock { state in
            state.items.keys.filter { $0.hasPrefix(directory + "/") }
                .map { String($0.dropFirst(directory.count + 1)) }
        }
    }
    func read(_ path: String) throws -> Data {
        guard let data = state.withLock({ $0.contents[path] }) else { throw CocoaError(.fileReadNoSuchFile) }
        return data
    }

    func perform(_ step: SandboxInstallStep) throws {
        if case .claim(let path) = step, state.withLock({ $0.items[path] != nil }) {
            throw SandboxError.separateUser("\(path) is already in use")
        }
        state.withLock { state in
            state.performed.append(step)
            switch step {
            case .directory(let path, let owner, let group, let mode):
                state.items[path] = SandboxFileItem(kind: .directory, owner: owner, group: group, mode: mode)
            case .claim(let path):
                state.items[path] = SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o600)
                state.contents[path] = Data()
            case .file(let path, let contents, let owner, let group, let mode):
                state.items[path] = SandboxFileItem(kind: .file, owner: owner, group: group, mode: mode)
                state.contents[path] = Data(contents.utf8)
            case .sudoers(let path, let contents):
                state.items[path] = SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o440)
                state.contents[path] = Data(contents.utf8)
            case .createGroup(let name, let gid): state.groups[name] = gid
            case .createUser(let name, let uid, let gid, let home):
                state.users[name] = SandboxAccountRecord(uid: uid, gid: gid, home: home)
            case .killProcesses, .removeLeftovers: break
            case .deleteUser(let name): state.users[name] = nil
            case .deleteGroup(let name): state.groups[name] = nil
            case .removeFile(let path):
                state.items[path] = nil
                state.contents[path] = nil
            case .removeTree(let path):
                for key in state.items.keys where key == path || key.hasPrefix(path + "/") {
                    state.items[key] = nil
                    state.contents[key] = nil
                }
            case .passwd(let path, let contents, _, _):
                state.items[path] = SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o644)
                state.contents[path] = Data(contents.utf8)
            case .copyExecutable(let path):
                state.items[path] = SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o755)
            case .removeEmptyDirectory(let path):
                if !state.items.keys.contains(where: { $0.hasPrefix(path + "/") }) { state.items[path] = nil }
            }
        }
    }
}

/// A pool installed into a fake Mac, with real lock files in a scratch directory.
struct SandboxUserFixture {
    let directory: URL
    let system = FakeSandboxUserSystem()
    let layout: SandboxUserLayout
    let owner = SandboxInstallOwner(name: "alex", uid: 501)

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "kinhin-pool-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        layout = SandboxUserLayout(
            root: directory.appendingPathComponent("pool").path,
            sudoersFile: directory.appendingPathComponent("sudoers").path,
            passwdFile: directory.appendingPathComponent("passwd").path, trustedOwner: 0)
        system.change {
            $0.items[layout.passwdFile] = SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o644)
            $0.contents[layout.passwdFile] = Data("root:*:0:0:System Administrator:/var/root:/bin/sh\n".utf8)
        }
    }

    var installer: SandboxUserInstaller { SandboxUserInstaller(system: system, layout: layout) }

    /// Installs into the fake and creates the lock files on disk, which the slots open.
    func install(users: Int = 2) throws {
        try installer.run(try installer.installPlan(owner: owner, users: users))
        try FileManager.default.createDirectory(atPath: layout.locks, withIntermediateDirectories: true)
        for index in 1...users where !FileManager.default.fileExists(atPath: layout.lock(index)) {
            try Data().write(to: URL(fileURLWithPath: layout.lock(index)))
        }
    }

    var accounts: [SandboxUserAccount] {
        get throws {
            try SandboxUserManifest.load(layout, system: system)?.accounts(in: layout) ?? []
        }
    }

    func remove() {
        // Scratch directory; a leftover is harmless.
        try? FileManager.default.removeItem(at: directory)
    }
}
