import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// This Mac. The reads work as any user; `perform` needs root and is used only by `sudo kinhin sandbox
/// install|uninstall`. It logs nothing, so running as root leaves no root-owned files in the caller's folders.
public struct LiveSandboxUserSystem: SandboxUserSystem {
    public init() {}

    public func userRecord(_ name: String) throws -> SandboxAccountRecord? {
        guard let record = try attributes("/Users/\(name)") else { return nil }
        return SandboxAccountRecord(
            uid: record["UniqueID"].flatMap(UInt32.init), gid: record["PrimaryGroupID"].flatMap(UInt32.init),
            home: record["NFSHomeDirectory"])
    }

    public func groupID(_ name: String) throws -> UInt32? {
        guard let record = try attributes("/Groups/\(name)") else { return nil }
        // A record without an id is not one kinhin finished; no real group has this one.
        return record["PrimaryGroupID"].flatMap(UInt32.init) ?? UInt32.max
    }

    public func groupMembers(_ name: String) throws -> [String] {
        let list = try attributes("/Groups/\(name)")?["GroupMembership"] ?? ""
        return list.split(separator: " ").map(String.init)
    }

    public func isIDTaken(_ id: UInt32) -> Bool {
        getpwuid(id) != nil || getgrgid(id) != nil
    }

    public func item(at path: String) -> SandboxFileItem? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        let type = info.st_mode & S_IFMT
        return SandboxFileItem(
            kind: type == S_IFREG ? .file : type == S_IFDIR ? .directory : .other, owner: info.st_uid,
            group: info.st_gid, mode: UInt16(info.st_mode & 0o7777))
    }

    public func entries(of directory: String) -> [String] {
        // A directory that cannot be listed is reported by the step that needs it.
        (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
    }

    public func read(_ path: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: path))
    }

    public func perform(_ step: SandboxInstallStep) throws {
        guard geteuid() == 0 else { throw SandboxError.separateUser("this needs root; run it with sudo") }
        switch step {
        case .directory(let path, let owner, let group, let mode):
            if mkdir(path, mode_t(mode)) != 0, errno != EEXIST { throw failure("mkdir \(path)") }
            guard item(at: path)?.kind == .directory else {
                throw SandboxError.separateUser("\(path) is not a directory")
            }
            guard lchown(path, owner, group) == 0, chmod(path, mode_t(mode)) == 0 else {
                throw failure("setting the owner of \(path)")
            }
        case .claim(let path):
            let descriptor = systemOpen(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
            guard descriptor >= 0 else {
                if errno == EEXIST { throw SandboxError.separateUser("\(path) is already in use") }
                throw failure("creating \(path)")
            }
            defer { close(descriptor) }
            guard fchown(descriptor, 0, 0) == 0, fchmod(descriptor, mode_t(0o600)) == 0, fsync(descriptor) == 0 else {
                throw failure("preparing \(path)")
            }
        case .file(let path, let contents, let owner, let group, let mode):
            try place(try staged(contents, beside: path, owner: owner, group: group, mode: mode), at: path)
        case .passwd(let path, let contents, _, _):
            try place(try staged(contents, beside: path, owner: 0, group: 0, mode: 0o644), at: path)
        case .copyExecutable(let path):
            try copyExecutable(to: path)
        case .sudoers(let path, let contents):
            try installSudoers(contents, at: path)
        case .removeFile(let path):
            if unlink(path) != 0, errno != ENOENT { throw failure("removing \(path)") }
        case .removeEmptyDirectory(let path):
            if rmdir(path) != 0, errno != ENOENT, errno != ENOTEMPTY { throw failure("removing \(path)") }
        case .createGroup, .createUser, .deleteUser, .deleteGroup, .removeTree:
            for command in step.commands { try check(command) }
        case .killProcesses, .removeLeftovers:
            // `pkill` and `crontab -r` exit 1 when there was nothing to remove.
            for command in step.commands { _ = try run(command) }
        }
    }

    // MARK: - Files

    private func staged(_ contents: String, beside path: String, owner: UInt32, group: UInt32, mode: UInt16)
        throws -> String
    {
        // `sudo` skips files in sudoers.d whose names contain a dot, so a half-written rule is never read.
        let target = URL(fileURLWithPath: path)
        let staging = target.deletingLastPathComponent()
            .appendingPathComponent(".\(target.lastPathComponent).\(getpid()).tmp").path
        unlink(staging)
        let descriptor = systemOpen(staging, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
        guard descriptor >= 0 else { throw failure("creating \(staging)") }
        defer { close(descriptor) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
        try handle.write(contentsOf: Data(contents.utf8))
        guard fchown(descriptor, owner, group) == 0, fchmod(descriptor, mode_t(mode)) == 0, fsync(descriptor) == 0
        else { throw failure("preparing \(staging)") }
        return staging
    }

    private func copyExecutable(to path: String) throws {
        guard let running = Bundle.main.executableURL?.resolvingSymlinksInPath() else {
            throw SandboxError.separateUser("cannot tell where this kinhin is")
        }
        let target = URL(fileURLWithPath: path)
        let staging = target.deletingLastPathComponent().appendingPathComponent(".kinhin.\(getpid()).tmp").path
        unlink(staging)
        try FileManager.default.copyItem(atPath: running.path, toPath: staging)
        guard lchown(staging, 0, 0) == 0, chmod(staging, 0o755) == 0 else {
            let error = failure("preparing \(staging)")
            unlink(staging)
            throw error
        }
        try place(staging, at: path)
    }

    private func place(_ staging: String, at path: String) throws {
        guard rename(staging, path) == 0 else {
            let error = failure("renaming onto \(path)")
            unlink(staging)
            throw error
        }
    }

    private func installSudoers(_ contents: String, at path: String) throws {
        let staging = try staged(contents, beside: path, owner: 0, group: 0, mode: 0o440)
        defer { unlink(staging) }
        try check(["/usr/sbin/visudo", "-cf", staging])
        // A rule that was working is put back, so a fault elsewhere in sudoers does not take it away.
        let previous = item(at: path)?.kind == .file ? try read(path) : nil
        try place(staging, at: path)
        do {
            try check(["/usr/sbin/visudo", "-c"])
        } catch {
            if let previous {
                let text = String(decoding: previous, as: UTF8.self)
                try place(try staged(text, beside: path, owner: 0, group: 0, mode: 0o440), at: path)
            } else {
                unlink(path)
            }
            throw error
        }
    }

    // MARK: - Commands

    /// The attributes of a local record, nil when there is none.
    private func attributes(_ record: String) throws -> [String: String]? {
        let result = try run(["/usr/bin/dscl", "-plist", ".", "-read", record])
        if result.status != 0 {
            guard result.error.contains("eDSRecordNotFound") else {
                throw SandboxError.separateUser("could not look up \(record): \(result.error)")
            }
            return nil
        }
        let plist = try PropertyListSerialization.propertyList(from: result.output, format: nil)
        guard let values = plist as? [String: [String]] else {
            throw SandboxError.separateUser("could not read the record \(record)")
        }
        return Dictionary(
            uniqueKeysWithValues: values.map { key, value in
                (String(key.split(separator: ":").last ?? ""), value.joined(separator: " "))
            })
    }

    private func check(_ argv: [String]) throws {
        let result = try run(argv)
        guard result.status == 0 else {
            throw SandboxError.separateUser("\(argv.joined(separator: " ")) failed: \(result.error)")
        }
    }

    /// Runs a system program by its full path, with an empty environment. `Shell` is not used: it is asynchronous
    /// and these are a handful of short commands.
    private func run(_ argv: [String]) throws -> (status: Int32, output: Data, error: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: argv.first ?? "/usr/bin/false")
        process.arguments = Array(argv.dropFirst())
        process.environment = [:]
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice
        try process.runWithClearSignalMask()
        // Each writes a few lines at most, far below a pipe's buffer, so reading one after the other cannot block.
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let text = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, data, text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func failure(_ what: String) -> SandboxError {
        SandboxError.separateUser("\(what): \(String(cString: strerror(errno)))")
    }
}
