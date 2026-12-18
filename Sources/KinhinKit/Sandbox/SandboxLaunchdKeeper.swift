import Foundation

/// Puts the login session's `launchd` back as it was after a sandboxed run that kept its connection to it (the
/// `xcode` profile under the person's own user: `xcodebuild` opens no project without one).
///
/// `launchd` asks no sandbox before it disables, enables or removes a loaded job, so such a run can do all three, and
/// a disabled job stays disabled. This notes which jobs are disabled and which are loaded before the run, and after
/// it enables or disables what changed and loads again what is gone and has a file in a LaunchAgents folder.
///
/// It undoes; it does not prevent. What the run read (`launchctl print`), a job it started, and a removed job without
/// such a file stay as the run left them, and so does everything if kinhin dies before the run ends. Only the login
/// session's domain (`gui/<uid>`) is looked at, and only runs of this process share a note of it. A change made by
/// the person, or by another program, while the run was going is put back as well: the two cannot be told apart.
public struct SandboxLaunchdKeeper: Sendable {
    /// What is noted before a run.
    public struct Snapshot: Sendable, Equatable {
        /// Every job `launchctl print-disabled` lists: true = disabled.
        var disabled: [String: Bool]
        /// The labels of the loaded jobs.
        var loaded: Set<String>
    }

    enum Change: Sendable, Equatable {
        case enable(String)
        case disable(String)
        /// Loaded before, gone now.
        case gone(String)

        var label: String {
            switch self {
            case .enable(let label), .disable(let label), .gone(let label): label
            }
        }
    }

    static let launchctl = "/bin/launchctl"

    let shell: any ShellRunning
    /// `gui/<uid>`: the login session's domain.
    let domain: String
    /// Where a removed job's file is looked for.
    let agentDirectories: [URL]
    /// Only jobs whose label starts with this are put back; nil = every job. For a test, which must leave the
    /// session of whoever runs it alone.
    let labelPrefix: String?

    /// The runs going on per domain, and the session as it was before the first of them. Runs that overlap share
    /// that one: with one each, the second would note what the first had changed, and put that back at its end.
    private struct Kept: Sendable {
        var runs: Int
        var before: Snapshot
    }
    private static let kept = Locked<[String: Kept]>([:])

    public init(
        shell: any ShellRunning = Shell(), domain: String? = nil, agentDirectories: [URL]? = nil,
        labelPrefix: String? = nil
    ) {
        self.labelPrefix = labelPrefix
        self.shell = shell
        self.domain = domain ?? "gui/\(getuid())"
        self.agentDirectories =
            agentDirectories
            ?? [
                URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/LaunchAgents"),
                URL(fileURLWithPath: "/Library/LaunchAgents"), URL(fileURLWithPath: "/System/Library/LaunchAgents"),
            ]
    }

    /// The session as it is now, or nil where `launchd` does not answer (no login session, as over SSH).
    public func snapshot() async -> Snapshot? {
        guard let disabled = await ask(["print-disabled", domain]), let printed = await ask(["print", domain]) else {
            return nil
        }
        return Snapshot(disabled: Self.parseDisabled(disabled), loaded: Self.parseServices(printed))
    }

    /// Notes the session before a run, unless a run that is still going already did. False if `launchd` did not
    /// answer: then nothing is put back after this run.
    public func begin() async -> Bool {
        let joined = Self.kept.withLock { kept -> Bool in
            guard var entry = kept[domain] else { return false }
            entry.runs += 1
            kept[domain] = entry
            return true
        }
        if joined { return true }
        guard let before = await snapshot() else {
            Log.warn(
                "sandbox",
                "launchd did not answer before the run, so what the run changes in it will not be put back")
            return false
        }
        Self.kept.withLock { kept in
            // Another run may have noted the session meanwhile; the earlier note stands.
            var entry = kept[domain] ?? Kept(runs: 0, before: before)
            entry.runs += 1
            kept[domain] = entry
        }
        return true
    }

    /// Puts the session back as it was before the first of the runs still going, and forgets it with the last.
    public func end() async {
        guard let before = Self.kept.withLock({ $0[domain]?.before }) else { return }
        await restore(before)
        Self.kept.withLock { kept in
            guard var entry = kept[domain] else { return }
            entry.runs -= 1
            kept[domain] = entry.runs > 0 ? entry : nil
        }
    }

    /// Undoes what changed since `before`, and logs each step: a change here means the run, or something beside it,
    /// touched the person's session.
    public func restore(_ before: Snapshot) async {
        guard let after = await snapshot() else {
            Log.warn("sandbox", "launchd did not answer after the run, so its jobs were not checked")
            return
        }
        for change in Self.changes(from: before, to: after) {
            if let labelPrefix, !change.label.hasPrefix(labelPrefix) { continue }
            switch change {
            case .enable(let label):
                await undo(["enable", "\(domain)/\(label)"], "a job was disabled during a sandboxed run: \(label)")
            case .disable(let label):
                await undo(["disable", "\(domain)/\(label)"], "a job was enabled during a sandboxed run: \(label)")
            case .gone(let label):
                // Apps come and go, and their jobs with them: only a job with a file is one to load again.
                guard let file = agentFile(for: label) else { continue }
                await undo(
                    ["bootstrap", domain, file.path], "a job was removed during a sandboxed run: \(label)", attempts: 3)
            }
        }
    }

    private func undo(_ arguments: [String], _ what: String, attempts: Int = 1) async {
        for attempt in 1...attempts {
            if await ask(arguments) != nil {
                Log.warn("sandbox", "\(what); put back (launchctl \(arguments[0]))")
                return
            }
            // `launchd` can still be taking a job down when asked to load it again. A cancelled wait only retries
            // sooner.
            if attempt < attempts { try? await Task.sleep(for: .milliseconds(300)) }
        }
        Log.warn("sandbox", "\(what); launchctl \(arguments[0]) could not put it back")
    }

    /// The output of `launchctl` with `arguments`, or nil if it failed.
    private func ask(_ arguments: [String]) async -> String? {
        do {
            let result = try await shell.run([Self.launchctl] + arguments, cwd: nil, timeout: 30)
            return result.exitCode == 0 ? result.stdout : nil
        } catch {
            return nil
        }
    }

    /// The file in a LaunchAgents folder whose job is `label`.
    func agentFile(for label: String) -> URL? {
        for directory in agentDirectories {
            let listed: [URL]?
            // A folder that is not there holds no job.
            listed = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let files = listed ?? []
            for file in files.sorted(by: { $0.path < $1.path }) where file.pathExtension == "plist" {
                guard
                    let data = FileManager.default.contents(atPath: file.path),
                    // A file that is no property list is no job.
                    let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                    plist["Label"] as? String == label
                else { continue }
                return file
            }
        }
        return nil
    }

    /// `"label" => disabled` lines (`true` and `false` on older systems).
    static func parseDisabled(_ output: String) -> [String: Bool] {
        var states: [String: Bool] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.trimmingCharacters(in: .whitespaces).components(separatedBy: "\" => ")
            guard parts.count == 2, parts[0].hasPrefix("\"") else { continue }
            switch parts[1] {
            case "disabled", "true": states[String(parts[0].dropFirst())] = true
            case "enabled", "false": states[String(parts[0].dropFirst())] = false
            default: continue
            }
        }
        return states
    }

    /// The last word of each line of the `services = { … }` block of `launchctl print <domain>`.
    static func parseServices(_ output: String) -> Set<String> {
        var labels = Set<String>()
        var inside = false
        for line in output.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if !inside {
                inside = text == "services = {"
            } else if text == "}" {
                break
            } else if let label = text.split(whereSeparator: \.isWhitespace).last {
                labels.insert(String(label))
            }
        }
        return labels
    }

    /// What to undo, in order: a disabled job cannot be loaded, so the enabling comes first.
    static func changes(from before: Snapshot, to after: Snapshot) -> [Change] {
        var changes: [Change] = []
        for (label, disabled) in after.disabled.sorted(by: { $0.key < $1.key }) {
            let was = before.disabled[label]
            if disabled, was != true { changes.append(.enable(label)) }
            if !disabled, was == true { changes.append(.disable(label)) }
        }
        return changes + before.loaded.subtracting(after.loaded).sorted().map(Change.gone)
    }
}
