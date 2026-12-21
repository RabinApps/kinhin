import Foundation

/// What root does for the ephemeral users: makes one, runs a shell as one, removes one, and checks that they can be
/// used. Run only by the root helper (`EphemeralUserCommand`), reached through the sudoers rule `ephemeralRule`.
///
/// Every operation first checks that the caller is the user the sandbox was installed for (`SUDO_UID` against the
/// manifest's owner), and that it is root. A name is used only after `EphemeralUser.isValid` accepts its record, so a
/// removal never touches an account kinhin did not make.
struct EphemeralUserRoot: Sendable {
    let layout: SandboxUserLayout
    let system: any SandboxUserSystem
    let effectiveUID: UInt32
    /// `SUDO_UID`: the user who asked. Nil when this was not run through `sudo`.
    let callerUID: UInt32?
    /// Eight lowercase hex digits for a new name. Injected so tests can pick names.
    let randomHex: @Sendable () -> String

    /// Makes a user for one run and returns it. Its record is checked before it is returned.
    func create() throws -> EphemeralUser {
        let manifest = try authorized()
        try requireRuns()
        for _ in 0..<EphemeralUser.attempts {
            let hex = randomHex()
            guard let name = EphemeralUser.name(hex: hex) else {
                throw refusal("a name of kinhin's could not be made from \(hex)")
            }
            guard try system.userRecord(name) == nil else { continue }
            guard let uid = EphemeralUser.idRange.first(where: { !system.isIDTaken($0) }) else {
                throw SandboxError.separateUser("no free id in \(EphemeralUser.idRange) for an ephemeral user")
            }
            let user = EphemeralUser(
                name: name, uid: uid, gid: manifest.gid, home: EphemeralUser.home(name, in: layout))
            do {
                try system.perform(.createUser(name: name, uid: uid, gid: manifest.gid, home: user.home))
                try system.perform(.directory(path: user.home, owner: uid, group: manifest.gid, mode: 0o700))
                guard
                    try system.userRecord(name)
                        == SandboxAccountRecord(uid: uid, gid: manifest.gid, home: user.home)
                else { throw refusal("the user \(name) was not recorded as made") }
            } catch {
                // Whatever was made is taken back; the error that stopped the creation is the one reported.
                do { try remove(name: name) } catch {
                    Log.warn("sandbox", "could not take back \(name) after a failed creation: \(error)")
                }
                throw error
            }
            return user
        }
        throw SandboxError.separateUser("could not pick a free name for an ephemeral user")
    }

    /// The argument list that runs a shell as `name` in its own launchd domain, reading its script on stdin. Refuses
    /// a name that is not an ephemeral user of this Mac.
    func runArguments(name: String) throws -> [String] {
        let user = try checked(name)
        return ["/bin/launchctl", "asuser", String(user.uid), "/usr/bin/sudo", "-n", "-H", "-u", user.name]
            + SandboxUserScripts.shell
    }

    /// Ends the user's processes, removes it and its home. Throws when anything is left, so a run never goes on with
    /// a user that still exists.
    func remove(name: String) throws {
        let manifest = try authorized()
        guard EphemeralUser.isValidName(name) else { throw refusal("\(name) is not a name kinhin makes") }
        let home = EphemeralUser.home(name, in: layout)
        if let record = try system.userRecord(name) {
            guard let uid = record.uid, let gid = record.gid, record.home == home,
                EphemeralUser.idRange.contains(uid), gid == manifest.gid
            else { throw refusal("\(name) is not an ephemeral user kinhin made") }
            // Only a user of the range is ever killed: root's processes are never a target.
            try system.perform(.killProcesses(uid: uid))
            try system.perform(.deleteUser(name: name))
        }
        if let item = system.item(at: home) {
            guard item.kind == .directory, EphemeralUser.idRange.contains(item.owner) else {
                throw refusal("\(home) is not the home of an ephemeral user")
            }
            try system.perform(.removeTree(path: home))
        }
        guard try system.userRecord(name) == nil, system.item(at: home) == nil else {
            throw SandboxError.separateUser("\(name) or \(home) could not be removed")
        }
    }

    /// Checks that this Mac can make and remove ephemeral users: the manifest, the directory of their homes, and that
    /// no home of an ephemeral user is left over. Throws with the reason.
    func probe() throws {
        _ = try authorized()
        guard let runs = system.item(at: layout.runs), runs.kind == .directory, runs.owner == 0,
            runs.mode & 0o022 == 0
        else {
            throw SandboxError.separateUser("\(layout.runs) is missing or not a directory only root can change")
        }
        _ = try system.userRecord("root")
        let leftovers = system.entries(of: layout.runs).filter(EphemeralUser.isValidName)
        guard leftovers.isEmpty else {
            throw SandboxError.separateUser(
                "ephemeral users left from an earlier run: \(leftovers.joined(separator: ", "))")
        }
    }

    // MARK: - Checks

    /// Root, and the user the sandbox was installed for. Returns the manifest.
    func authorized() throws -> SandboxUserManifest {
        guard effectiveUID == 0 else { throw SandboxError.separateUser("this needs root; it is run with sudo") }
        guard let manifest = try SandboxUserManifest.load(layout, system: system) else {
            throw SandboxError.separateUser("the sandbox users are not installed")
        }
        guard let callerUID, callerUID == manifest.ownerUID else {
            throw SandboxError.separateUser("only the user the sandbox users were installed for may use them")
        }
        return manifest
    }

    /// The record of `name`, as an ephemeral user of this Mac. Refuses one that is missing or not kinhin's.
    func checked(_ name: String) throws -> EphemeralUser {
        let manifest = try authorized()
        guard EphemeralUser.isValidName(name), let record = try system.userRecord(name),
            let uid = record.uid, let gid = record.gid, let home = record.home
        else { throw refusal("\(name) is not an ephemeral user of this Mac") }
        let user = EphemeralUser(name: name, uid: uid, gid: gid, home: home)
        guard user.isValid(in: layout, group: manifest.gid),
            system.item(at: home)?.kind == .directory, system.item(at: home)?.owner == uid
        else { throw refusal("\(name) is not an ephemeral user kinhin made") }
        return user
    }

    private func requireRuns() throws {
        guard let runs = system.item(at: layout.runs), runs.kind == .directory, runs.owner == 0 else {
            throw SandboxError.separateUser("\(layout.runs) is missing; run `sudo kinhin sandbox setup` again")
        }
    }

    private func refusal(_ why: String) -> SandboxError {
        SandboxError.separateUser(why)
    }
}
