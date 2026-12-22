import Foundation

/// One task instance: how it is built and how scripts reach it.
struct TaskGuest: Sendable {
    let name: String
    let runtime: any Runtime
    let route: RepoRoute
    let limits: TaskSlotLimits
    let running: @Sendable () async throws -> [TaskSlotOccupant]
    /// Runs a script in the guest over stdin, handing over stdout as it is written.
    let stream:
        @Sendable (_ address: String?, _ script: String, _ onOutput: @escaping @Sendable (String) -> Void)
            async throws -> ShellResult

    var bootTimeout: TimeInterval { TimeInterval(route.bootTimeout) }

    static let workDirectory = "\"$HOME/kinhin-task\""
    static let prepareScript = "mkdir -p \(workDirectory)\n"
}

/// One attempt running in its own VM or container.
struct VMTaskExecution: TaskExecution {
    let output: AsyncStream<String>
    let process: Task<Int32, Error>
    let guest: TaskGuest
    let address: String?
    let slots: TaskInstanceSlots

    static func start(
        guest: TaskGuest, address: String?, request: TaskExecutionRequest, slots: TaskInstanceSlots
    ) -> VMTaskExecution {
        let output = TaskOutputQueue()
        let script = script(for: request)
        let process = Task<Int32, Error> {
            defer { output.finish() }
            let result = try await Shell.$retainedOutputBytes.withValue(TaskOutputQueue.retainedBytes) {
                try await guest.stream(address, script) { output.append($0) }
            }
            try Task.checkCancellation()
            // The script's stderr is in stdout; what is left here is the transport itself failing.
            if result.exitCode != 0, !result.stderr.isEmpty { output.appendLast(result.stderr) }
            return result.exitCode
        }
        return VMTaskExecution(output: output.stream, process: process, guest: guest, address: address, slots: slots)
    }

    /// Lets the rest of a task's script use what `kinhin-toolchain install` installed. The helper is a separate program:
    /// it hands new PATH entries and cache variables over in the two files a CI job reads between steps. A task has one
    /// step, so this function reads them at once. Not defined in an image without the helper, so a check of the tools
    /// still finds it missing. Bash 3.2-compatible.
    static let toolchainFunction = #"""
        if command -v kinhin-toolchain >/dev/null 2>&1; then
        kinhin-toolchain() {
          local kinhin_dir kinhin_line kinhin_status=0
          kinhin_dir=$(mktemp -d) || return 1
          GITHUB_PATH="$kinhin_dir/path" GITHUB_ENV="$kinhin_dir/env" command kinhin-toolchain "$@" || kinhin_status=$?
          if [ -f "$kinhin_dir/path" ]; then
            while IFS= read -r kinhin_line; do export PATH="$kinhin_line:$PATH"; done < "$kinhin_dir/path"
          fi
          if [ -f "$kinhin_dir/env" ]; then
            while IFS= read -r kinhin_line; do export "${kinhin_line?}"; done < "$kinhin_dir/env"
          fi
          rm -rf "$kinhin_dir"
          return "$kinhin_status"
        }
        fi
        """#

    /// The program the guest shell reads on stdin. The braces make it read all of it first, so a command in `run`
    /// that reads stdin gets nothing instead of the rest of the script.
    static func script(for request: TaskExecutionRequest) -> String {
        var variables = request.environment
        variables["KINHIN_TASK"] = request.task.name
        variables["KINHIN_TASK_RUN_ID"] = request.runID
        variables["KINHIN_TASK_ATTEMPT"] = String(request.attempt)
        var lines = ["exec 2>&1", "{", RunnerBootstrap.guestLoginPathPrelude, toolchainFunction]
        for (name, value) in variables.sorted(by: { $0.key < $1.key }) {
            lines.append("export \(name)=\(HostTaskExecutor.singleQuoted(value))")
        }
        lines += TaskSecretFiles.guestLines(request.secrets)
        lines.append("cd \(TaskGuest.workDirectory) || exit 125")
        lines.append(request.task.run)
        lines.append("} </dev/null")
        return lines.joined(separator: "\n") + "\n"
    }

    func wait() async throws -> Int32 {
        try await process.value
    }

    func cancel() async {
        process.cancel()
    }

    func destroy() async {
        process.cancel()
        await Self.destroy(guest, slots: slots)
    }

    /// Tears the instance down and frees its slot. Detached: a cancelled caller must not skip it.
    static func destroy(_ guest: TaskGuest, slots: TaskInstanceSlots) async {
        await Task.detached {
            var removed = false
            for attempt in 1...2 where !removed {
                do {
                    try await guest.runtime.teardown(id: guest.name)
                    removed = true
                } catch {
                    let outcome = attempt == 1 ? "retrying" : "a later sweep tries again"
                    Log.warn("tasks", "removing \(guest.name) failed, \(outcome): \(error.localizedDescription)")
                }
            }
            slots.release(guest.name, instanceMayRemain: !removed)
        }.value
    }

    // MARK: - Artifacts

    /// The guest is not trusted: nothing it sends is unpacked on this Mac. Each file's name is checked, its bytes
    /// come back as base64 and this side writes them.
    func collectArtifacts(matching patterns: [String], into destination: URL) async throws -> [String] {
        try await Self.collect(
            matching: patterns, into: destination, directory: TaskGuest.workDirectory
        ) { try await guestOutput($0, limit: $1) }
    }

    /// Fetches the matching files of `directory` (a shell word) through `run`, which runs a script where the files
    /// are and returns its output, at most the given number of bytes. The sandbox user's runs use this too.
    static func collect(
        matching patterns: [String], into destination: URL, directory: String,
        run: (_ script: String, _ limit: Int) async throws -> String
    ) async throws -> [String] {
        guard !patterns.isEmpty else { return [] }
        let marker = "kinhin-artifact-\(UUID().uuidString)"
        let listing = try await run(Self.listScript(marker: marker, directory: directory), Self.maxListingBytes)
        let files = Self.parseListing(listing, marker: marker)
        let selected = Self.select(files, matching: patterns)
        guard !selected.isEmpty else { return [] }
        let transfer = try await run(
            Self.fetchScript(selected, marker: marker, directory: directory),
            Self.transferLimit(files, selected: selected, marker: marker))
        let parts = transfer.components(separatedBy: marker).dropFirst().dropLast()
        guard parts.count == selected.count else {
            throw TaskError.runtime(.artifactCountMismatch(received: parts.count, expected: selected.count))
        }
        var copied: [String] = []
        var bytes = 0
        for (path, encoded) in zip(selected, parts) {
            guard let data = Data(base64Encoded: String(encoded), options: .ignoreUnknownCharacters) else {
                throw TaskError.runtime(.artifactUnreadable(path: path))
            }
            bytes += data.count
            // The listed sizes are the guest's word; this is the limit.
            guard bytes <= HostTaskExecutor.maxArtifactBytes else { break }
            let target = destination.appendingPathComponent(path)
            guard Self.isInside(target, destination) else {
                throw TaskError.runtime(.artifactOutsideDestination(path: path))
            }
            try Paths.createPrivateDirectory(target.deletingLastPathComponent())
            try Paths.writePrivateFile(data, to: target)
            copied.append(path)
        }
        return copied
    }

    static let maxListingBytes = 16 * 1_024 * 1_024

    /// What `fetchScript` prints when every file has its listed size (base64 in lines of 76, a marker before each),
    /// plus room for noise from the transport. A guest that sends more is cut off before it fills this Mac's memory.
    static func transferLimit(_ files: [(path: String, size: Int)], selected: [String], marker: String) -> Int {
        let sizes = Dictionary(files.map { ($0.path, $0.size) }, uniquingKeysWith: max)
        return selected.reduce(1_024 * 1_024) { total, path in
            let encoded = ((sizes[path] ?? 0) + 2) / 3 * 4
            return total + encoded + encoded / 76 + marker.utf8.count + 1
        }
    }

    private func guestOutput(_ script: String, limit: Int) async throws -> String {
        let result = try await Shell.$outputLimit.withValue(limit) {
            try await guest.runtime.execRegistration(guest.name, ip: address, script, timeout: 600)
        }
        guard result.succeeded else {
            throw TaskError.runtime(.guestArtifactReadFailed(detail: result.failureExcerpt))
        }
        return result.stdout
    }

    /// The marker, then `<size> ./<path>` and a NUL per regular file (symlinks are not followed or listed, and nothing
    /// named `.git` is entered). Nothing after the marker when the run put a link in place of `directory`: it would name
    /// files of wherever the link leads.
    static func listScript(marker: String, directory: String = TaskGuest.workDirectory) -> String {
        """
        if [ -L \(directory) ]; then printf '%s' '\(marker)'; exit 0; fi
        cd \(directory) || exit 1
        printf '%s' '\(marker)'
        find . -iname .git -prune -o -type f -exec sh -c 'for f; do printf "%s %s\\0" "$(wc -c < "$f" | tr -d " ")" "$f"; done' sh {} +
        """
    }

    static func fetchScript(
        _ paths: [String], marker: String, directory: String = TaskGuest.workDirectory
    ) -> String {
        var lines = ["[ ! -L \(directory) ] && cd \(directory) || exit 1"]
        for path in paths {
            lines.append("printf '%s' '\(marker)'")
            lines.append("base64 < \(HostTaskExecutor.singleQuoted("./" + path)) || exit 1")
        }
        lines.append("printf '%s' '\(marker)'")
        return lines.joined(separator: "\n") + "\n"
    }

    static func parseListing(_ output: String, marker: String) -> [(path: String, size: Int)] {
        guard let start = output.range(of: marker) else { return [] }
        // A real listing names each file once; a repeat could carry another size past the checks on the first.
        var seen: Set<String> = []
        // Split on bytes, as the filesystem does: as a `Character`, a `/` joins a combining mark after it or a prepend
        // scalar before it, and the `..` beside it goes unseen.
        return output[start.upperBound...].utf8.split(separator: 0).compactMap { entry in
            let fields = entry.split(separator: UInt8(ascii: " "), maxSplits: 1)
            guard fields.count == 2, let size = Int(String(decoding: fields[0], as: UTF8.self)), size >= 0,
                fields[1].starts(with: "./".utf8)
            else { return nil }
            let path = String(decoding: fields[1].dropFirst(2), as: UTF8.self)
            guard isArtifactPath(path), seen.insert(path).inserted else { return nil }
            return (path, size)
        }
    }

    /// A relative path with no control characters and no empty, `.`, `..` or `.git` component.
    private static func isArtifactPath(_ path: String) -> Bool {
        !path.unicodeScalars.contains { $0.properties.generalCategory == .control }
            && path.utf8.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false).allSatisfy {
                !$0.isEmpty && !$0.elementsEqual(".".utf8) && !$0.elementsEqual("..".utf8)
                    && !ArtifactCopier.isGit(String(decoding: $0, as: UTF8.self))
            }
    }

    /// Whether `target` is below `directory` once `.` and `..` are taken out, compared as bytes.
    static func isInside(_ target: URL, _ directory: URL) -> Bool {
        target.standardized.path.utf8.starts(with: (directory.standardized.path + "/").utf8)
    }

    /// The matching paths, sorted, within the same file and byte limits as `HostTaskExecution`.
    static func select(_ files: [(path: String, size: Int)], matching patterns: [String]) -> [String] {
        var selected: [String] = []
        var bytes = 0
        for file in files.sorted(by: { $0.path < $1.path })
        where patterns.contains(where: { fnmatch($0, file.path, 0) == 0 }) {
            guard selected.count < HostTaskExecutor.maxArtifactFiles,
                file.size <= HostTaskExecutor.maxArtifactBytes - bytes
            else {
                Log.warn("tasks", "artifact limit reached; \(file.path) and later files were not collected")
                break
            }
            selected.append(file.path)
            bytes += file.size
        }
        return selected
    }
}
