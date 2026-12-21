import Foundation

/// What root does for the ephemeral users: makes one, runs a shell as one, removes one, and checks that they can be
/// used. Run only by the root helper (`EphemeralUserCommand`), reached through the sudoers rule `ephemeralRule`.
///
/// A run is a slot (`EphemeralUser.slots`). `create` claims the first free slot, writes the new user's record into the
/// slot's file under the runs directory, which only root can change, and returns the slot. `run` and `remove` take the
/// slot number and read the record from that file: the name is never taken from argv, so the sudoers rule names
/// only fixed commands.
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

    /// Makes a user for one run in a free slot and returns it, with its slot. Its record is checked before it is
    /// returned; a failure takes back what was made and releases the slot.
    func create() throws -> EphemeralUser {
        let manifest = try authorized()
        try requireRuns()
        let slot = try claimSlot()
        do {
            return try makeUser(manifest: manifest, slot: slot)
        } catch {
            // The error that stopped the creation is the one reported; a claimed slot that stays is refused by `run`
            // (an empty file), and `remove` frees it.
            try? system.perform(.removeFile(path: EphemeralUser.slotPath(slot, in: layout)))
            throw error
        }
    }

    /// Runs the shell argument list for the user in `slot`, reading its script on stdin. Refuses a slot that holds no
    /// ephemeral user of this Mac.
    func runArguments(slot: Int) throws -> [String] {
        let user = try slotUser(slot)
        return ["/bin/launchctl", "asuser", String(user.uid), "/usr/bin/sudo", "-n", "-H", "-u", user.name]
            + SandboxUserScripts.shell
    }

    /// Ends the user's processes, removes it and its home, then releases the slot. Throws when anything is left, so
    /// a run never goes on with a user that still exists. A slot with nothing in it is already free.
    func remove(slot: Int) throws {
        let manifest = try authorized()
        let path = try slotPath(slot)
        guard let item = system.item(at: path) else { return }
        guard item.kind == .file, item.owner == 0 else { throw refusal("slot \(slot) is not kinhin's") }
        let text = try String(decoding: system.read(path), as: UTF8.self)
        if !text.isEmpty {
            try removeUser(try EphemeralUser.record(text, slot: slot, layout: layout), manifest: manifest)
        }
        try system.perform(.removeFile(path: path))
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

    // MARK: - Making and removing

    private func makeUser(manifest: SandboxUserManifest, slot: Int) throws -> EphemeralUser {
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
                name: name, uid: uid, gid: manifest.gid, home: EphemeralUser.home(name, in: layout), slot: slot)
            do {
                try system.perform(.createUser(name: name, uid: uid, gid: manifest.gid, home: user.home))
                try system.perform(.directory(path: user.home, owner: uid, group: manifest.gid, mode: 0o700))
                guard
                    try system.userRecord(name)
                        == SandboxAccountRecord(uid: uid, gid: manifest.gid, home: user.home)
                else { throw refusal("the user \(name) was not recorded as made") }
                try system.perform(
                    .file(
                        path: EphemeralUser.slotPath(slot, in: layout), contents: user.recordText, owner: 0, group: 0,
                        mode: 0o600))
            } catch {
                // Whatever was made is taken back; the error that stopped the creation is the one reported.
                do { try removeUser(user, manifest: manifest) } catch {
                    Log.warn("sandbox", "could not take back \(name) after a failed creation: \(error)")
                }
                throw error
            }
            return user
        }
        throw SandboxError.separateUser("could not pick a free name for an ephemeral user")
    }

    /// Takes the first slot with nothing in it. `.claim` is exclusive, so two creations cannot take the same one.
    private func claimSlot() throws -> Int {
        for slot in EphemeralUser.slots where system.item(at: EphemeralUser.slotPath(slot, in: layout)) == nil {
            do {
                try system.perform(.claim(path: EphemeralUser.slotPath(slot, in: layout)))
                return slot
            } catch {
                continue  // taken between the look and the claim: try the next
            }
        }
        throw SandboxError.separateUser("all \(EphemeralUser.slots.count) ephemeral user slots are in use")
    }

    /// Removes `user` as recorded: only when its record, home and id are the ones kinhin makes. Does not touch the
    /// slot file.
    private func removeUser(_ user: EphemeralUser, manifest: SandboxUserManifest) throws {
        guard user.isValid(in: layout, group: manifest.gid) else {
            throw refusal("\(user.name) is not an ephemeral user kinhin made")
        }
        if let record = try system.userRecord(user.name) {
            guard let uid = record.uid, let gid = record.gid, record.home == user.home,
                EphemeralUser.idRange.contains(uid), gid == manifest.gid
            else { throw refusal("\(user.name) is not an ephemeral user kinhin made") }
            // Only a user of the range is ever killed: root's processes are never a target.
            try system.perform(.killProcesses(uid: uid))
            try system.perform(.deleteUser(name: user.name))
        }
        if let item = system.item(at: user.home) {
            guard item.kind == .directory, EphemeralUser.idRange.contains(item.owner) else {
                throw refusal("\(user.home) is not the home of an ephemeral user")
            }
            try system.perform(.removeTree(path: user.home))
        }
        guard try system.userRecord(user.name) == nil, system.item(at: user.home) == nil else {
            throw SandboxError.separateUser("\(user.name) or \(user.home) could not be removed")
        }
    }

    // MARK: - Checks

    /// The user recorded in `slot`, checked against this Mac. Refuses a slot with nothing in it, or one whose record is
    /// not an ephemeral user of this Mac.
    private func slotUser(_ slot: Int) throws -> EphemeralUser {
        let manifest = try authorized()
        let path = try slotPath(slot)
        guard let item = system.item(at: path), item.kind == .file, item.owner == 0, item.mode & 0o077 == 0 else {
            throw refusal("no ephemeral user is in slot \(slot)")
        }
        let text = String(decoding: try system.read(path), as: UTF8.self)
        // Claimed but not yet written: nothing is in the slot.
        guard !text.isEmpty else { throw refusal("no ephemeral user is in slot \(slot)") }
        let stored = try EphemeralUser.record(text, slot: slot, layout: layout)
        guard stored.isValid(in: layout, group: manifest.gid), let record = try system.userRecord(stored.name),
            record == SandboxAccountRecord(uid: stored.uid, gid: stored.gid, home: stored.home),
            system.item(at: stored.home)?.kind == .directory, system.item(at: stored.home)?.owner == stored.uid
        else { throw refusal("\(stored.name) is not an ephemeral user kinhin made") }
        return stored
    }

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

    private func slotPath(_ slot: Int) throws -> String {
        guard EphemeralUser.slots.contains(slot) else { throw refusal("slot \(slot) is not one kinhin uses") }
        return EphemeralUser.slotPath(slot, in: layout)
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
