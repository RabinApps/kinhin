import Foundation

/// The sandbox Atlassian's runner and its shims run in on a Linux host: bubblewrap, then Landlock.
///
/// Bubblewrap gives the runner namespaces of its own and a root that is an empty tmpfs, with nothing but what Java and
/// Atlassian's scripts need bound in, read-only: the libraries and the loader, a few files of `/etc` (`passwd`, `group`,
/// `hosts` and `nsswitch.conf` written for it), the runner package, the shims, an empty home and the `kinhin` it starts
/// through. `/usr/bin` and `/bin` hold the allowed commands only, each a file of its own. It may write `work` and `tmp`
/// alone. Its network is a namespace with loopback only, where `socat` turns the relay's port into the Unix socket
/// `control/relay` (`OutsideRunnerTunnel`), so the relay still decides where a connection may go.
///
/// The helper hands `work`, the runner's folder and the five shares to the step, so none of them may turn into a link
/// after it has looked: each is bound onto itself, and a mount point cannot be renamed, removed or replaced (EBUSY).
/// A hard link cannot cross a mount (EXDEV). That is the Seatbelt profile's `deny file-write*` on those paths.
///
/// Bubblewrap cannot say what may run, nor keep the runner from reading all it shows. `kinhin __outside-runner-exec`
/// does, with Landlock (`OutsideRunnerLandlock`), and then becomes the runner's shell.
struct OutsideRunnerBubblewrap: Sendable {
    /// Paths resolved on the host.
    struct Tools: Sendable, Equatable {
        let bubblewrap: String
        let socat: String
        /// The `kinhin` that confines itself in the sandbox and becomes the shell; the shims' copy serves.
        let cli: String
    }

    /// What a path on the host is, as the builder needs to know it.
    enum Entry: Sendable, Equatable {
        case missing
        case directory
        case file
        case link(String)
    }

    /// The host's files, as the builder reads them; a test gives its own.
    struct FileSystem: Sendable {
        var entry: @Sendable (String) -> Entry
        /// The file a path ends at, every link followed; nil when there is none.
        var realFile: @Sendable (String) -> String?
        /// The loader an ELF program names.
        var interpreter: @Sendable (String) -> String?

        static let live = FileSystem(
            entry: { path in
                var info = stat()
                guard lstat(path, &info) == 0 else { return .missing }
                switch info.st_mode & S_IFMT {
                case S_IFDIR: return .directory
                case S_IFLNK:
                    // A link gone since the lstat is missing.
                    guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else {
                        return .missing
                    }
                    return .link(target)
                default: return .file
                }
            },
            realFile: { path in
                guard let real = OutsideRunnerLayout.resolved(URL(fileURLWithPath: path)) else { return nil }
                var isFolder: ObjCBool = false
                guard FileManager.default.fileExists(atPath: real.path, isDirectory: &isFolder), !isFolder.boolValue
                else { return nil }
                return real.path
            },
            interpreter: OutsideRunnerLandlock.interpreter(of:))
    }

    let layout: OutsideRunnerLayout
    /// The runner package with its JDK, resolved.
    let program: URL
    let runnerFolder: String
    /// The loopback port Java's proxy settings name; `socat` serves it.
    let relayPort: UInt16
    let tools: Tools
    var fileSystem: FileSystem = .live
    /// `commands`. A test adds programs to try what Java could do by itself.
    var allowed = Self.commands

    /// Atlassian's scripts' commands as on a Mac, without `sw_vers` and `sysctl`, which Linux does not have. `ps` too:
    /// the runner asks it, with flags only macOS knows, and logs that it failed.
    static let commands = [
        "/bin/bash", "/bin/cat", "/bin/chmod", "/bin/echo", "/bin/ls", "/bin/mkdir", "/bin/ps", "/bin/rm", "/bin/sh",
        "/bin/sleep", "/usr/bin/env", "/usr/bin/false", "/usr/bin/grep", "/usr/bin/id", "/usr/bin/nohup",
        "/usr/bin/touch", "/usr/bin/true", "/usr/bin/uname", "/usr/bin/xargs",
    ]
    /// Where `socat` is in the sandbox.
    static let socat = "/usr/bin/socat"
    static let hostname = "kinhin-runner"

    /// Folders and links of libraries and the loader; each one the host has is bound, or made the same link.
    fileprivate static let libraries = ["/lib", "/lib32", "/lib64", "/libx32", "/usr/lib", "/usr/lib32", "/usr/lib64"]
    fileprivate static let certificates = ["/etc/ssl/certs", "/usr/share/ca-certificates"]
    fileprivate static let zoneinfo = "/usr/share/zoneinfo"
    /// The files `writeFiles` makes, bound at `/etc/<name>`.
    static let etcFiles = ["group", "hosts", "nsswitch.conf", "passwd"]

    var launcher: String { tools.bubblewrap }

    /// Bubblewrap's arguments for the runner: `socat` in the background, then Java with `java`, its arguments.
    func runnerArguments(java: [String], infoDescriptor: Int32? = nil) throws -> [String] {
        let javaHome = OutsideRunnerProgram.javaHome(program: program, host: .linux).path
        // Through the link: socat would take a comma or colon in the path for one of its own.
        let relay = layout.link.appendingPathComponent("control/relay").path
        let script =
            "\(Self.socat) TCP-LISTEN:\(relayPort),bind=127.0.0.1,fork,reuseaddr "
            + "\(ShellWord.quoted("UNIX-CONNECT:\(relay)")) & exec \(ShellWord.quoted(javaHome + "/bin/java")) \"$@\""
        return try arguments(
            command: ["/bin/sh", "-c", script, "sh"] + java, socat: true, ports: [relayPort],
            infoDescriptor: infoDescriptor)
    }

    /// Bubblewrap's arguments for `bash -c script bash arguments…` in the same sandbox, without the relay.
    func scriptArguments(_ script: String, _ arguments: [String], infoDescriptor: Int32? = nil) throws -> [String] {
        try self.arguments(
            command: ["/bin/bash", "-c", script, "bash"] + arguments, socat: false, ports: [],
            infoDescriptor: infoDescriptor)
    }

    /// The child's process ID from what `--info-fd` wrote: the sandbox's first process, whose end ends all in it.
    static func childPID(info: Data) -> pid_t? {
        guard let object = try? JSONSerialization.jsonObject(with: info) as? [String: Any],  // nil: not bwrap's JSON
            let pid = object["child-pid"] as? Int, pid > 0, pid <= Int(Int32.max)
        else { return nil }
        return pid_t(pid)
    }

    /// The `/etc` files the sandbox gets instead of the host's: this user alone, and loopback named.
    static func etcContents(user: String, uid: uid_t, group: String, gid: gid_t, home: String) -> [String: String] {
        [
            "passwd": "\(user):x:\(uid):\(gid)::\(home):/bin/sh\n",
            "group": "\(group):x:\(gid):\n",
            "hosts": "127.0.0.1\tlocalhost \(hostname)\n::1\tlocalhost ip6-localhost ip6-loopback\n",
            "nsswitch.conf": "passwd: files\ngroup: files\nhosts: files\n",
        ]
    }

    /// Writes the `/etc` files into `layout.sandboxEtc`.
    func writeFiles() throws {
        try Paths.createPrivateDirectory(layout.sandboxEtc)
        let (uid, gid) = (getuid(), getgid())
        let group = getgrgid(gid).map { String(cString: $0.pointee.gr_name) } ?? NSUserName()
        let files = Self.etcContents(
            user: NSUserName(), uid: uid, group: group, gid: gid, home: layout.link.appendingPathComponent("home").path)
        for (name, text) in files {
            try Paths.writePrivateFile(Data(text.utf8), to: layout.sandboxEtc.appendingPathComponent(name))
        }
    }

    private func arguments(command: [String], socat: Bool, ports: [UInt16], infoDescriptor: Int32?) throws -> [String] {
        var mounts = Mounts(fileSystem: fileSystem)
        mounts.system()
        try mounts.commands(allowed, socat: socat ? tools.socat : nil)
        let runner = layout.work.appendingPathComponent(runnerFolder).path
        let shares = OutsideRunnerRequest.shareNames.sorted().map { "\(runner)/\($0)" }
        let etc = Self.etcFiles.map { layout.sandboxEtc.appendingPathComponent($0).path }
        for (source, name) in zip(etc, Self.etcFiles) { mounts.bind(source, "/etc/\(name)", writable: false) }
        for path in [program.path, layout.shims.path, layout.home.path, layout.logback.path, tools.cli] {
            mounts.bind(path, path, writable: false)
        }
        // The broker's and the relay's sockets and the secret's FIFO: a socket and a FIFO open on a read-only mount.
        mounts.bind(layout.control.path, layout.control.path, writable: false)
        // `work` first, then each folder below it onto itself.
        for path in [layout.work.path, runner] + shares + [layout.temporary.path] {
            mounts.bind(path, path, writable: true)
        }
        mounts.arguments += ["--symlink", layout.root.path, layout.link.path]
        mounts.arguments += ["--remount-ro", "/usr/bin", "--remount-ro", "/bin", "--remount-ro", "/"]

        let javaHome = OutsideRunnerProgram.javaHome(program: program, host: .linux)
        let java = javaHome.appendingPathComponent("bin/java").path
        let loaders = Set((mounts.programs + [java]).compactMap(fileSystem.interpreter)).sorted()
        let rules = OutsideRunnerLandlock(
            execute: mounts.executables + loaders + [javaHome.path, layout.shims.path],
            write: [layout.work.path, layout.temporary.path, "/dev/null"],
            read: mounts.readable + [
                "/etc", "/usr/bin", "/bin", "/dev", program.path, layout.shims.path,
                layout.home.path, layout.logback.path, tools.cli, layout.control.path,
            ],
            ports: ports)

        let namespaces = [
            "--unshare-user", "--unshare-pid", "--unshare-net", "--unshare-ipc", "--unshare-uts",
            "--unshare-cgroup-try",
            "--die-with-parent", "--new-session", "--cap-drop", "ALL", "--clearenv", "--hostname", Self.hostname,
        ]
        let environment = OutsideRunnerProgram.environment(layout: layout, host: .linux).sorted { $0.key < $1.key }
            .flatMap { ["--setenv", $0.key, $0.value] }
        let info = infoDescriptor.map { ["--info-fd", String($0)] } ?? []
        let result =
            namespaces + environment + ["--tmpfs", "/", "--proc", "/proc", "--dev", "/dev"] + mounts.arguments
            + ["--chdir", layout.home.path] + info + ["--", tools.cli, OutsideRunnerExecCommand.command]
            + rules.arguments + ["--"] + command
        for path in mounts.paths + rules.execute + rules.write + rules.read + [layout.link.path, layout.root.path]
        where !Self.isPlainPath(path) {
            throw OutsideRunnerRequest.Refused(what: "a folder whose path cannot be given to bubblewrap")
        }
        return result
    }

    /// Absolute, and free of control characters.
    static func isPlainPath(_ path: String) -> Bool {
        path.hasPrefix("/") && !path.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
    }
}

/// The mounts of one sandbox, in order, and what Landlock must let it read and run.
private struct Mounts {
    let fileSystem: OutsideRunnerBubblewrap.FileSystem
    var arguments: [String] = []
    /// Every path given to bubblewrap.
    var paths: [String] = []
    var readable: [String] = []
    /// The allowed commands, where the sandbox has them.
    var executables: [String] = []
    /// The same commands, where the host has them.
    var programs: [String] = []

    init(fileSystem: OutsideRunnerBubblewrap.FileSystem) { self.fileSystem = fileSystem }

    mutating func bind(_ source: String, _ destination: String, writable: Bool) {
        arguments += [writable ? "--bind" : "--ro-bind", source, destination]
        paths += [source, destination]
    }

    /// The libraries and the loader, `ld.so.cache`, the time zone and the certificate store.
    mutating func system() {
        for path in OutsideRunnerBubblewrap.libraries {
            switch fileSystem.entry(path) {
            case .directory:
                bind(path, path, writable: false)
                readable.append(path)
            case .link(let target): arguments += ["--symlink", target, path]
            case .file, .missing: continue
            }
        }
        if fileSystem.entry("/etc/ld.so.cache") == .file {
            bind("/etc/ld.so.cache", "/etc/ld.so.cache", writable: false)
        }
        // Java names the time zone by where `/etc/localtime` leads.
        switch fileSystem.entry("/etc/localtime") {
        case .link(let target):
            arguments += ["--symlink", target, "/etc/localtime"]
            if fileSystem.entry(OutsideRunnerBubblewrap.zoneinfo) == .directory {
                bind(OutsideRunnerBubblewrap.zoneinfo, OutsideRunnerBubblewrap.zoneinfo, writable: false)
                readable.append(OutsideRunnerBubblewrap.zoneinfo)
            }
        case .file: bind("/etc/localtime", "/etc/localtime", writable: false)
        case .directory, .missing: break
        }
        for path in OutsideRunnerBubblewrap.certificates where fileSystem.entry(path) == .directory {
            bind(path, path, writable: false)
            readable.append(path)
        }
    }

    /// `/usr/bin` and `/bin` with each allowed command the host has, as the file it is, and `socat` when asked.
    mutating func commands(_ commands: [String], socat: String?) throws {
        arguments += ["--tmpfs", "/usr/bin", "--tmpfs", "/bin"]
        for command in commands {
            guard let real = resolve(command) else {
                guard !["/bin/sh", "/bin/bash"].contains(command) else {
                    throw OutsideRunnerRequest.Refused(what: "a sandbox for the runner without \(command)")
                }
                continue
            }
            bind(real, command, writable: false)
            executables.append(command)
            programs.append(real)
        }
        guard let socat else { return }
        guard let real = fileSystem.realFile(socat) else {
            throw OutsideRunnerRequest.Refused(what: "a sandbox for the runner without socat")
        }
        bind(real, OutsideRunnerBubblewrap.socat, writable: false)
        executables.append(OutsideRunnerBubblewrap.socat)
        programs.append(real)
    }

    /// The command where it is, else in the other of `/bin` and `/usr/bin`: a distribution without merged `/usr`
    /// keeps some of them in the other one.
    private func resolve(_ command: String) -> String? {
        let name = (command as NSString).lastPathComponent
        let other = command.hasPrefix("/bin/") ? "/usr/bin/\(name)" : "/bin/\(name)"
        return fileSystem.realFile(command) ?? fileSystem.realFile(other)
    }
}

extension OutsideRunnerLayout {
    /// The `/etc` files bubblewrap binds in (`OutsideRunnerBubblewrap.writeFiles`).
    var sandboxEtc: URL { root.appendingPathComponent("etc", isDirectory: true) }
}
