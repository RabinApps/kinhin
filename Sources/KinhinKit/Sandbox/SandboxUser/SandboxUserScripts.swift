import Foundation

/// The scripts a sandbox user's shell reads on stdin. Each begins by checking that it is that user, so a mistake
/// about who runs it can end no processes and remove no files.
enum SandboxUserScripts {
    static let darwinTempPrefix = "kinhin-darwin-temp="

    static func workDirectory(_ account: SandboxUserAccount) -> String { "\(runDirectory(account))/work" }
    static func runDirectory(_ account: SandboxUserAccount) -> String { "\(account.home)/run" }

    static func guardLines(_ account: SandboxUserAccount) -> [String] {
        [
            "[ \"$(/usr/bin/id -u)\" = \(ShellWord.singleQuoted(String(account.uid))) ] && "
                + "[ \"$(/usr/bin/id -un)\" = \(ShellWord.singleQuoted(account.name)) ] || "
                + "{ echo 'kinhin: not the sandbox user' >&2; exit 97; }",
            "cd / || exit 96",
            // `sudo` is started with an empty environment.
            "export PATH=/usr/bin:/bin:/usr/sbin:/sbin",
        ]
    }

    /// Ends every process of the user but `pkill` and its ancestors, this shell among them; exits 94 when one is
    /// still there afterwards. (Darwin's `kill -1` ends the shell that sends it too, see `endProcesses`.)
    static func killLines(_ account: SandboxUserAccount) -> [String] {
        [
            "for _ in 1 2 3 4 5 6 7 8 9 10; do /usr/bin/pkill -9 -U \(account.uid) || break; /bin/sleep 0.1; done",
            "if /usr/bin/pgrep -U \(account.uid) >/dev/null; then exit 94; fi",
        ]
    }

    /// Removes what is in `directory`, leaving it. Links are removed, never followed: `-P` throughout, and `find`
    /// without `-L`. What a plain delete removes goes first: a run can leave a great many folders, and unlocking them
    /// one at a time takes longer than the whole clean-up may. A run may have set flags, ACLs and modes to keep a file,
    /// so those are then taken off what is left: flags and modes of the whole tree at once, and last each folder's
    /// before `find` goes into it.
    static func emptyLines(_ directory: String) -> [String] { emptyLines(word: ShellWord.singleQuoted(directory)) }

    /// `path` is a shell word, already quoted.
    private static func emptyLines(word path: String) -> [String] {
        let delete = "/usr/bin/find -P \(path) -mindepth 1 -delete"
        return [
            "\(delete) 2>/dev/null",
            "/usr/bin/chflags -R -P nouchg,nouappnd \(path) 2>/dev/null",
            "/bin/chmod -R -P u+rwX \(path) 2>/dev/null",
            "\(delete) 2>/dev/null",
            "/usr/bin/find -P \(path) -type d -exec /usr/bin/chflags nouchg,nouappnd {} \\; "
                + "-exec /bin/chmod -N {} \\; -exec /bin/chmod u+rwx {} \\;",
            "/usr/bin/chflags -R -P nouchg,nouappnd \(path) 2>/dev/null",
            // `chmod -R -P -N` would follow a link to take its target's ACL off, and leave the link its own.
            "/usr/bin/find -P \(path) -type l -exec /bin/chmod -h u+rwx {} + -exec /bin/chmod -h -N {} + 2>/dev/null",
            "/usr/bin/find -P \(path) ! -type l -exec /bin/chmod -N {} + 2>/dev/null",
            "/bin/chmod -R -P u+rwX \(path) 2>/dev/null",
            delete,
        ]
    }

    /// Ends every process of the user at once, which also catches one that keeps forking. The shell running this is
    /// one of them, so nothing may follow, and the script's exit status says nothing.
    static func endProcesses(_ account: SandboxUserAccount) -> String {
        program(guardLines(account) + ["kill -9 -1 2>/dev/null"])
    }

    /// Run before and after every run, after `endProcesses`: ends what is left of the user's processes and removes
    /// its files. Exits 95 when its home, its Darwin temp directory or a linker folder of its is still there
    /// afterwards, and the user is then not used. Prints the user's Darwin temp directory.
    static func clean(_ account: SandboxUserAccount) -> String {
        var lines = guardLines(account)
        // Only when there is one: neither may be left to start something after this.
        lines.append("if [ -n \"$(/usr/bin/crontab -l 2>/dev/null)\" ]; then /usr/bin/crontab -r; fi")
        lines += killLines(account)
        lines += emptyLines(account.home)
        lines += linkerScratchLines()
        lines.append(
            "/usr/bin/find -P /private/tmp /private/var/tmp /Users/Shared -mindepth 1 "
                + "-user \(account.uid) -delete 2>/dev/null")
        lines += darwinLines()
        lines += [
            requireEmptyLine(word: ShellWord.singleQuoted(account.home), name: "the sandbox user's home"), "exit 0",
        ]
        return program(lines)
    }

    /// Removes the folders an `xcode` run may make outside its own (`SandboxPolicy.detachedLinkerScratch`), locked or
    /// not. Only this user's: others, you among them, have folders by that name too.
    static func linkerScratchLines(in folder: String = "/private/tmp") -> [String] {
        ["for dir in \(ShellWord.singleQuoted(folder))/TemporaryDirectory.*; do"]
            + [
                // `-O` looks through a link, and there is nothing to empty in one.
                "  if [ -L \"$dir\" ]; then \(removeLinkOrFile) 2>/dev/null; continue; fi",
                "  [ -O \"$dir\" ] || continue",
            ] + emptyLines(word: "\"$dir\"").map { "  { \($0); } 2>/dev/null" }
            + [
                "  /usr/bin/find -P \"$dir\" -delete 2>/dev/null",
                "  if [ -e \"$dir\" ]; then echo \"kinhin: could not remove $dir\" >&2; exit 95; fi",
                "done",
            ]
    }

    /// Empties the user's Darwin temp and cache directories, where an `xcode` run can lock files too, and prints the
    /// temp directory once it is empty. A path that does not look like one of them is left alone and not printed, so
    /// no run is given it. Only the temp directory must end empty: no run can write in the other.
    static func darwinLines(
        getconf: String = "/usr/bin/getconf", roots: [String] = ["/var/folders", "/private/var/folders"]
    ) -> [String] {
        let expected = roots.map { "\(ShellWord.singleQuoted($0))/?*/?*/[TC]" }.joined(separator: "|")
        return [
            "for name in DARWIN_USER_TEMP_DIR DARWIN_USER_CACHE_DIR; do",
            "  dir=\"$(\(ShellWord.singleQuoted(getconf)) \"$name\")\"",
            "  dir=\"${dir%/}\"",
            "  case \"$dir\" in *//*|*/./*|*/../*) continue ;; \(expected)) ;; *) continue ;; esac",
            // The sandbox keeps a run from replacing the directory itself. Were one to, its link is not followed.
            "  if [ -L \"$dir\" ] || [ ! -d \"$dir\" ]; then",
            "    \(removeLinkOrFile) 2>/dev/null",
            "    /bin/mkdir -m 700 \"$dir\" || exit 95",
            "  fi",
            // `/var` is a link, which the slash gets `find -P` through.
            "  dir=\"$dir/\"",
        ] + emptyLines(word: "\"$dir\"").map { "  { \($0); } 2>/dev/null" }
            + [
                "  /bin/chmod 700 \"$dir\"",
                "  if [ \"$name\" = DARWIN_USER_TEMP_DIR ]; then",
                "    \(requireEmptyLine(word: "\"$dir\"", name: "the Darwin temp directory"))",
                "    printf '\(darwinTempPrefix)%s\\n' \"$dir\"",
                "  fi",
                "done",
            ]
    }

    /// Removes `$dir` itself, a link or a file that may be locked.
    private static let removeLinkOrFile =
        "{ /usr/bin/chflags -h nouchg,nouappnd \"$dir\"; /bin/chmod -h u+rwx \"$dir\"; /bin/chmod -h -N \"$dir\"; "
        + "/bin/rm -f \"$dir\"; }"

    /// Exits 95 unless the directory `path`, a quoted shell word, is empty. One that `find` cannot read is not: its
    /// complaint counts as something found.
    static func requireEmptyLine(word path: String, name: String) -> String {
        "[ -z \"$(/usr/bin/find -P \(path) -mindepth 1 -print -quit 2>&1)\" ] || "
            + "{ echo \(ShellWord.singleQuoted("kinhin: \(name) is not empty")) >&2; exit 95; }"
    }

    /// The Darwin temp directory `clean` printed, without a trailing slash, when it looks like one.
    static func darwinTemp(in output: String) -> String? {
        guard let line = output.split(separator: "\n").last(where: { $0.hasPrefix(darwinTempPrefix) }) else {
            return nil
        }
        var path = String(line.dropFirst(darwinTempPrefix.count))
        if path.hasSuffix("/") { path.removeLast() }
        guard path.range(of: #"^(/private)?/var/folders/[A-Za-z0-9_+./-]+$"#, options: .regularExpression) != nil,
            !path.split(separator: "/").contains("..")
        else { return nil }
        return path
    }

    /// Writes the run's files as the sandbox user and starts `srt` on them. Every value arrives in this text, read
    /// from stdin, and is written with the shell's own `printf`, so none is an argument or a variable of a process
    /// outside the sandbox.
    ///
    /// Before any of that the shell gives way to one without a connection to `launchd` (`SandboxDetach`, run from
    /// `helper`), which reads the rest of this text, and nothing goes on if `launchd` still answers it.
    static func run(
        _ account: SandboxUserAccount, plan: SrtLauncher.Plan, directory: SandboxTaskDirectory,
        secrets: [String: String], allowRead: [String], helper: String, launchctl: String = "/bin/launchctl"
    ) -> String {
        let detach = ([helper] + SandboxDetach.arguments + shell).map(ShellWord.singleQuoted).joined(separator: " ")
        var lines = ["exec 2>&1"] + guardLines(account) + ["umask 077"]
        lines.append(
            "if \(ShellWord.singleQuoted(launchctl)) managername >/dev/null 2>&1; then "
                + "echo 'kinhin: the run can still reach launchd; nothing was run' >&2; exit 98; fi")
        for path in allowRead {
            let message =
                "kinhin: the sandbox user cannot read the allow_read path \(path); it can read no home "
                + "folder. Move the files, or use isolation: shared"
            lines.append(
                "[ -r \(ShellWord.singleQuoted(path)) ] || { printf '%s\\n' \(ShellWord.singleQuoted(message)); exit 125; }"
            )
        }
        let folders =
            [
                directory.root, directory.work, directory.home, directory.temporary, directory.derivedData,
                directory.shims, directory.gitTemplate,
            ] + (secrets.isEmpty ? [] : [directory.secrets])
        lines.append(
            "/bin/mkdir -p \(folders.map { ShellWord.singleQuoted($0.path) }.joined(separator: " ")) || exit 125")
        var files = [(directory.settingsFile, plan.settings), (directory.script, plan.script)]
        files.append((directory.supervisor, plan.supervisor))
        if let launcher = plan.launcher { files.append((directory.launcher, launcher)) }
        files += plan.shims.map { (directory.shims.appendingPathComponent($0.name), $0.contents) }
        files += secrets.sorted { $0.key < $1.key }.map {
            (directory.secrets.appendingPathComponent($0.key), Data($0.value.utf8))
        }
        for (url, contents) in files {
            let text = String(decoding: contents, as: UTF8.self)
            lines.append(
                "printf '%s' \(ShellWord.singleQuoted(text)) > \(ShellWord.singleQuoted(url.path)) || exit 125")
        }
        for shim in plan.shims {
            lines.append(
                "/bin/chmod 700 \(ShellWord.singleQuoted(directory.shims.appendingPathComponent(shim.name).path)) || exit 125"
            )
        }
        lines.append(plan.argv.map(ShellWord.singleQuoted).joined(separator: " "))
        lines.append("exit $?")
        // The first shell reads no further than this `exec`; the new one reads what follows.
        return program(["exec 2>&1"] + guardLines(account)) + "exec \(detach) || exit 98\n" + program(lines)
    }

    static let shell = ["/bin/bash", "--noprofile", "--norc", "-s"]

    /// The braces make the shell read the whole program before it runs any of it, so a command that reads stdin
    /// gets nothing instead of the rest of the script.
    private static func program(_ lines: [String]) -> String {
        "{\n" + lines.joined(separator: "\n") + "\n} </dev/null\n"
    }
}
