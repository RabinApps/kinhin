import Foundation

/// The person `install` is for: who ran `sudo`, or with `--dry-run` without it, who runs this.
public struct SandboxInstallOwner: Sendable, Equatable {
    public var name: String
    public var uid: UInt32

    public init(name: String, uid: UInt32) {
        self.name = name
        self.uid = uid
    }

    /// Under `sudo` (`effectiveUID` 0) the owner is `SUDO_USER`, whose id must agree with `SUDO_UID`. A root shell
    /// without them is refused: there is nobody to write the rule for.
    public static func resolve(
        effectiveUID: UInt32, environment: [String: String], current: SandboxInstallOwner,
        lookup: (String) -> UInt32?
    ) throws -> SandboxInstallOwner {
        guard effectiveUID == 0 else { return current }
        guard let name = environment["SUDO_USER"], let id = environment["SUDO_UID"].flatMap(UInt32.init),
            lookup(name) == id, id >= 500
        else {
            throw SandboxError.separateUser("run this with sudo from your own account, not from a root shell")
        }
        return SandboxInstallOwner(name: name, uid: id)
    }
}

/// Plans and carries out `kinhin sandbox install` and `uninstall`. A plan is made from reads only, so `--dry-run`
/// prints exactly the steps a real run performs.
public struct SandboxUserInstaller: Sendable {
    public struct Plan: Sendable, Equatable {
        public var steps: [SandboxInstallStep]
        /// What was left alone and why.
        public var notes: [String]
        /// How many users an install leaves behind.
        public var users = 0
        /// True when a setup of kinhin's already exists for this owner, so the plan updates it in place rather than
        /// creating one.
        public var update = false
    }

    let system: any SandboxUserSystem
    let layout: SandboxUserLayout

    public init(system: any SandboxUserSystem, layout: SandboxUserLayout = .standard) {
        self.system = system
        self.layout = layout
    }

    public func run(_ plan: Plan, report: (SandboxInstallStep) -> Void = { _ in }) throws {
        for step in plan.steps {
            report(step)
            try system.perform(step)
        }
    }

    // MARK: - Install

    /// Creates what is missing of a pool of `users`, and sets every user's record again, so an install cut off part
    /// way is completed. With no `users` an installed pool keeps its size. Refuses a user, group or file of one of its names that no
    /// earlier install of kinhin's created.
    public func installPlan(owner: SandboxInstallOwner, users requested: Int? = nil) throws -> Plan {
        let existing = try SandboxUserManifest.load(layout, system: system)
        let count = requested ?? existing?.users.count ?? SandboxUserLayout.defaultPoolSize
        guard SandboxUserLayout.poolSizeRange.contains(count) else {
            throw SandboxError.separateUser(
                "the pool has \(SandboxUserLayout.poolSizeRange.lowerBound) to "
                    + "\(SandboxUserLayout.poolSizeRange.upperBound) users")
        }
        guard SandboxUserLayout.isValidOwner(owner.name), owner.uid >= 500 else {
            throw SandboxError.separateUser("the user '\(owner.name)' cannot be written into a sudoers rule safely")
        }
        let manifest =
            try existing.map { try extended($0, owner: owner, users: count) }
            ?? fresh(owner: owner, users: count)
        let update = existing != nil
        let accounts = manifest.accounts(in: layout)

        var steps: [SandboxInstallStep] = [.directory(path: layout.root, owner: 0, group: 0, mode: 0o755)]
        // Before anything it lists exists, so an install cut off half way can be resumed or removed.
        steps.append(
            .file(path: layout.manifest, contents: try Self.encoded(manifest), owner: 0, group: 0, mode: 0o644))
        steps.append(.directory(path: layout.locks, owner: 0, group: 0, mode: 0o755))
        // Where root makes each ephemeral user's home (`EphemeralUserRoot`); only root can change it.
        steps.append(.directory(path: layout.runs, owner: 0, group: 0, mode: 0o755))
        if try system.groupID(SandboxUserLayout.groupName) != manifest.gid {
            steps.append(.createGroup(name: SandboxUserLayout.groupName, gid: manifest.gid))
        }
        for account in accounts {
            // A whole record is left alone: macOS can refuse to rewrite an account's home.
            let record = try system.userRecord(account.name)
            if record?.uid == nil || record?.gid == nil || record?.home == nil {
                steps.append(.createUser(name: account.name, uid: account.uid, gid: account.gid, home: account.home))
            }
            try requireDirectory(account.home)
            steps.append(.directory(path: account.home, owner: account.uid, group: account.gid, mode: 0o700))
            if system.item(at: account.lockFile) == nil {
                steps.append(
                    .file(path: account.lockFile, contents: "", owner: owner.uid, group: 0, mode: 0o600))
            }
        }
        try requireDirectory(layout.binaries)
        steps.append(.directory(path: layout.binaries, owner: 0, group: 0, mode: 0o755))
        steps.append(.copyExecutable(path: layout.helper))
        let passwd = try passwdText()
        let kept = Self.lines(of: passwd).filter { !Self.isPasswdLine($0, of: accounts) }
        let others = accounts.filter { account in kept.contains { $0.hasPrefix("\(account.name):") } }
        guard others.isEmpty else {
            throw SandboxError.separateUser(
                "\(layout.passwdFile) already lists \(others.map(\.name).joined(separator: ", ")) differently")
        }
        if let step = passwdStep(from: passwd, to: kept + accounts.map(Self.passwdLine)) { steps.append(step) }
        // Last, so the rule never names an account that is not there yet.
        steps.append(
            .sudoers(
                path: layout.sudoersFile,
                contents: try SandboxSudoers.rule(owner: owner.name, accounts: accounts)
                    + SandboxSudoers.ephemeralRule(owner: owner.name, helper: layout.helper)))
        return Plan(steps: steps, notes: [], users: accounts.count, update: update)
    }

    private func fresh(owner: SandboxInstallOwner, users count: Int) throws -> SandboxUserManifest {
        var taken: [String] = []
        if try system.groupID(SandboxUserLayout.groupName) != nil {
            taken.append("the group \(SandboxUserLayout.groupName)")
        }
        for index in SandboxUserLayout.poolSizeRange
        where try system.userRecord(SandboxUserLayout.name(index)) != nil {
            taken.append("the user \(SandboxUserLayout.name(index))")
        }
        if system.item(at: layout.sudoersFile) != nil { taken.append(layout.sudoersFile) }
        if let root = system.item(at: layout.root),
            root.kind != .directory || root.owner != layout.trustedOwner || !system.entries(of: layout.root).isEmpty
        {
            taken.append(layout.root)
        }
        guard taken.isEmpty else {
            throw SandboxError.separateUser(
                "\(taken.joined(separator: ", ")) already exists and kinhin did not create it. Nothing was changed")
        }
        var used = Set<UInt32>()
        let gid = try freeID(&used)
        let users = try (1...count).map { SandboxUserManifest.User(index: $0, uid: try freeID(&used)) }
        return SandboxUserManifest(owner: owner.name, ownerUID: owner.uid, gid: gid, users: users)
    }

    private func extended(_ manifest: SandboxUserManifest, owner: SandboxInstallOwner, users count: Int) throws
        -> SandboxUserManifest
    {
        guard manifest.owner == owner.name, manifest.ownerUID == owner.uid else {
            throw SandboxError.separateUser(
                "the sandbox users are installed for \(manifest.owner). Uninstall them first")
        }
        guard count >= manifest.users.count else {
            throw SandboxError.separateUser("\(manifest.users.count) users are installed. Uninstall to have fewer")
        }
        // `UInt32.max`: a group record an install left without its id, which this one finishes.
        if let gid = try system.groupID(SandboxUserLayout.groupName), gid != manifest.gid, gid != .max {
            throw SandboxError.separateUser("the group \(SandboxUserLayout.groupName) is not the one kinhin created")
        }
        for account in manifest.accounts(in: layout) {
            guard let record = try system.userRecord(account.name) else { continue }
            // A field not written yet is what an install cut off part way leaves.
            guard record.uid ?? account.uid == account.uid, record.gid ?? account.gid == account.gid,
                record.home ?? account.home == account.home
            else {
                throw SandboxError.separateUser(
                    "the user \(account.name) is not as kinhin created it. Uninstall, then install again")
            }
        }
        var manifest = manifest
        var used = Set(manifest.users.map(\.uid) + [manifest.gid])
        for index in 1...count where !manifest.users.contains(where: { $0.index == index }) {
            let name = SandboxUserLayout.name(index)
            guard try system.userRecord(name) == nil else {
                throw SandboxError.separateUser("the user \(name) already exists and kinhin did not create it")
            }
            manifest.users.append(.init(index: index, uid: try freeID(&used)))
        }
        return manifest
    }

    private func freeID(_ used: inout Set<UInt32>) throws -> UInt32 {
        guard let id = SandboxUserLayout.idRange.first(where: { !used.contains($0) && !system.isIDTaken($0) }) else {
            throw SandboxError.separateUser("no free user or group id in \(SandboxUserLayout.idRange)")
        }
        used.insert(id)
        return id
    }

    /// What keeps a run from giving up `launchd`: the helper, which only its owner may change, and each user's line
    /// in `/etc/passwd`.
    static func detachProblems(
        _ manifest: SandboxUserManifest, _ layout: SandboxUserLayout, system: any SandboxUserSystem
    ) -> [String] {
        var problems: [String] = []
        let helper = system.item(at: layout.helper)
        if helper?.kind != .file || helper?.owner != layout.trustedOwner || (helper?.mode ?? 0) & 0o022 != 0 {
            problems.append("\(layout.helper) is missing or not root's")
        }
        // A file that cannot be read lists nobody, which the next line reports.
        let text = (try? system.read(layout.passwdFile)).map { String(decoding: $0, as: UTF8.self) }
        let listed = Set(lines(of: text ?? ""))
        for account in manifest.accounts(in: layout) where !listed.contains(passwdLine(account)) {
            problems.append("\(layout.passwdFile) does not list \(account.name)")
        }
        return problems
    }

    // MARK: - /etc/passwd

    static func passwdLine(_ account: SandboxUserAccount) -> String {
        "\(account.name):*:\(account.uid):\(account.gid):kinhin sandbox:\(account.home):/usr/bin/false"
    }

    /// Whether `line` is exactly what `install` writes for one of `accounts`.
    private static func isPasswdLine(_ line: String, of accounts: [SandboxUserAccount]) -> Bool {
        accounts.contains { passwdLine($0) == line }
    }

    /// The file's lines, without the empty one after the last newline.
    static func lines(of text: String) -> [String] {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    /// Refuses to go on without the file: writing one of kinhin's lines alone would take every other account out.
    private func passwdText() throws -> String {
        guard system.item(at: layout.passwdFile)?.kind == .file,
            let text = String(data: try system.read(layout.passwdFile), encoding: .utf8), !text.isEmpty
        else {
            throw SandboxError.separateUser("\(layout.passwdFile) is not a file kinhin can read; nothing was changed")
        }
        return text
    }

    /// Nil when no line changes.
    private func passwdStep(from text: String, to lines: [String]) -> SandboxInstallStep? {
        let before = Self.lines(of: text)
        let added = lines.filter { !before.contains($0) }
        let removed = before.filter { !lines.contains($0) }
        guard !added.isEmpty || !removed.isEmpty else { return nil }
        return .passwd(
            path: layout.passwdFile, contents: lines.map { "\($0)\n" }.joined(), added: added, removed: removed)
    }

    private func requireDirectory(_ path: String) throws {
        if let item = system.item(at: path), item.kind != .directory {
            throw SandboxError.separateUser("\(path) is not a directory")
        }
    }

    private static func encoded(_ manifest: SandboxUserManifest) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(manifest), as: UTF8.self) + "\n"
    }

    // MARK: - Uninstall

    /// Removes what the manifest lists, and nothing that is no longer as `install` made it. The rule goes first and
    /// the manifest last, so a cut-off uninstall can be run again. `trustUnreadableSudoers` is for a non-root
    /// `--dry-run`, where root-only files cannot be read and the step is shown anyway; a real run leaves a rule it
    /// cannot read in place rather than delete a file it cannot confirm kinhin wrote.
    public func uninstallPlan(trustUnreadableSudoers: Bool = false) throws -> Plan {
        guard let manifest = try SandboxUserManifest.load(layout, system: system) else {
            return Plan(steps: [], notes: ["no sandbox users are installed"])
        }
        let busy = manifest.accounts(in: layout).filter {
            FileManager.default.fileExists(atPath: $0.lockFile) && FileLock.isHeld(URL(fileURLWithPath: $0.lockFile))
        }
        guard busy.isEmpty else {
            throw SandboxError.separateUser(
                "a task is running as \(busy.map(\.name).joined(separator: ", ")). Wait for it, or stop it, first")
        }
        var steps: [SandboxInstallStep] = []
        var notes: [String] = []
        if system.item(at: layout.sudoersFile) != nil {
            // Readable by root alone, which `uninstall` is; the failure is handled below for a dry run without sudo.
            let text = (try? system.read(layout.sudoersFile)).map { String(decoding: $0, as: UTF8.self) }
            if text?.hasPrefix(SandboxSudoers.marker) ?? trustUnreadableSudoers {
                steps.append(.removeFile(path: layout.sudoersFile))
            } else if text == nil {
                notes.append("\(layout.sudoersFile) could not be read to confirm kinhin wrote it and is left in place")
            } else {
                notes.append("\(layout.sudoersFile) was not written by kinhin and is left in place")
            }
        }
        for account in manifest.accounts(in: layout) {
            let record = try system.userRecord(account.name)
            let ours = record.map {
                ($0.uid ?? account.uid) == account.uid && ($0.gid ?? account.gid) == account.gid
                    && ($0.home ?? account.home) == account.home
            }
            if ours != false {
                steps.append(.killProcesses(uid: account.uid))
                // Only while the account is there: its number may since have gone to someone else.
                if ours == true { steps.append(.removeLeftovers(name: account.name, uid: account.uid)) }
            }
            if system.item(at: account.home) != nil { steps.append(.removeTree(path: account.home)) }
            switch ours {
            case true?: steps.append(.deleteUser(name: account.name))
            case false?:
                notes.append("the user \(account.name) is no longer the one kinhin created and is left in place")
            case nil: break
            }
        }
        if let gid = try system.groupID(SandboxUserLayout.groupName) {
            if gid == manifest.gid || gid == .max, try system.groupMembers(SandboxUserLayout.groupName).isEmpty {
                steps.append(.deleteGroup(name: SandboxUserLayout.groupName))
            } else {
                notes.append("the group \(SandboxUserLayout.groupName) was changed by someone and is left in place")
            }
        }
        let passwd = try passwdText()
        let kept = Self.lines(of: passwd).filter { !Self.isPasswdLine($0, of: manifest.accounts(in: layout)) }
        if let step = passwdStep(from: passwd, to: kept) { steps.append(step) }
        if system.item(at: layout.binaries) != nil { steps.append(.removeTree(path: layout.binaries)) }
        if system.item(at: layout.locks) != nil { steps.append(.removeTree(path: layout.locks)) }
        if system.item(at: layout.runs) != nil { steps.append(.removeEmptyDirectory(path: layout.runs)) }
        steps.append(.removeFile(path: layout.manifest))
        steps.append(.removeEmptyDirectory(path: layout.root))
        return Plan(steps: steps, notes: notes)
    }
}
