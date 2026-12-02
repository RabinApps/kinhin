import Foundation
import Synchronization

// MARK: - Guest tail script

/// Live step output from inside an instance, for the forges whose own API has none yet.
///
/// - GitHub (and scale sets) and Azure DevOps: the agent writes each step's output to
/// `<runner>/_diag/pages/<timeline>_<step>_<n>.log` as the step runs (one file per step, every line prefixed with a
/// UTC timestamp), long before GitHub publishes the job's log, which only appears once the whole job has finished.
/// - Gitea and Forgejo: the API has no log at all, so the runner is started with `log.job.dir` set and the copy it
///   keeps of each task's log (`run-N/joblogs/<time>-task-<id>.log`, written as the job runs) is streamed.
/// - GitLab, Buildkite and Bitbucket: their APIs serve a running job's log, so nothing is read from the instance.
///
/// `StepLogTail.script` runs in the instance next to the runner and streams new bytes of those files to stdout; the
/// host files them into `GuestLogBuffer`. The runner flushes a page in chunks and deletes it after upload, so the
/// stream is near-live for chatty steps and a step's final chunk can be missed: the forge's log covers a finished job.
enum StepLogTail {
    /// Introduces a new page file in the stream: `RS`, `KINHIN-STEP <ordinal>`, newline. RS (0x1E) never occurs in
    /// ordinary output, so job output cannot forge a header.
    static let marker: Character = "\u{1E}"
    static let markerWord = "KINHIN-STEP "
    /// How long the script runs before it exits on its own, in seconds.
    static let lifetime: TimeInterval = 6 * 3600

    /// Bash for the guest (Linux and macOS; no associative arrays, no GNU-only flags). Offsets live in a private
    /// temp directory so a page that grows is read from where it left off, and a deleted page is simply skipped. It
    /// exits on its own after six hours so an exec the host could not kill never lingers.
    static let script = #"""
        d="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-steptail.XXXXXX")" || exit 0
        trap 'rm -rf "$d"' EXIT
        n=0
        last=""
        while [ "$SECONDS" -lt 21600 ]; do
          for f in "$HOME"/actions-runner*/_diag/pages/*.log /opt/actions-runner*/_diag/pages/*.log \
                   "$HOME"/azure-agent/*/_diag/pages/*.log /opt/azure-agent/*/_diag/pages/*.log \
                   "$HOME"/gitea-runner/run-*/joblogs/*.log /opt/gitea-runner/run-*/joblogs/*.log; do
            [ -f "$f" ] || continue
            k="$(printf '%s' "$f" | tr '/ ' '__')"
            if [ ! -f "$d/$k.ord" ]; then
              n=$((n + 1))
              echo "$n" > "$d/$k.ord"
              echo 0 > "$d/$k.off"
            fi
            off="$(cat "$d/$k.off")"
            size="$(wc -c < "$f" | tr -d ' ')"
            if [ "$size" -gt "$off" ]; then
              # A header only when the file changes: one file's bytes stay contiguous, so a multi-byte
              # character split across two chunks is not cut by a header.
              if [ "$last" != "$f" ]; then
                # The runner (actions-runner is 1, actions-runner-N is N; anything else 1) and the job the page
                # belongs to (the page's name up to the first underscore: the job's timeline id), so several
                # runners on one VM, and the successive jobs of a non-ephemeral runner, stay apart.
                case "$f" in
                  */actions-runner-[0-9]*/*) r="${f#*/actions-runner-}"; r="${r%%/*}" ;;
                  *) r=1 ;;
                esac
                b="${f##*/}"; b="${b%.log}"; b="${b%%_*}"
                printf '\036KINHIN-STEP %s %s %s\n' "$(cat "$d/$k.ord")" "$r" "$b"
                last="$f"
              fi
              tail -c +$((off + 1)) "$f" | head -c $((size - off))
              echo "$size" > "$d/$k.off"
            fi
          done
          sleep 1
        done
        """#
}

enum StepLogStreamError: LocalizedError {
    case unsupported

    var errorDescription: String? { "this runtime cannot stream live step output" }
}

extension Runtime {
    func streamExec(
        _ id: String, ip: String?, _ script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws {
        throw StepLogStreamError.unsupported
    }

    /// Streams the runner's live step output into `buffer` until the task is cancelled, the instance goes away or
    /// the runtime has no live output (then it returns quietly and the forge's log is all there is).
    func streamStepLogs(_ id: String, ip: String?, into buffer: GuestLogBuffer) async {
        // The script exits on its own after six hours, and a classic runner's instance outlives that: start it
        // again. A stream that ends sooner means the instance is gone (or its transport failed), so stop.
        while !Task.isCancelled {
            Log.info(id, "streaming live step output")
            let began = Date()
            do {
                try await streamExec(id, ip: ip, StepLogTail.script, timeout: StepLogTail.lifetime + 60) {
                    buffer.append($0)
                }
                Log.info(id, "live step output stream ended")
            } catch is CancellationError {
                return
            } catch StepLogStreamError.unsupported {
                Log.info(id, "live step output is not available on this runtime; the forge's log is used")
                return
            } catch {
                // Info, not debug: this is why the pipeline pane shows no output for a running job.
                Log.info(id, "live step output ended: \(error.localizedDescription)")
            }
            guard Date().timeIntervalSince(began) >= StepLogTail.lifetime - 60 else { return }
        }
    }
}

// MARK: - Buffer

/// The live output of one instance's job, as sections (one per runner page file, in the order they appeared; the
/// last is the step running now). Lines are timestamp-stripped and secret-redacted before they are stored. Bounded:
/// the oldest text is dropped past `limit` characters.
final class GuestLogBuffer: Sendable {
    struct Section: Sendable, Equatable {
        var ordinal: Int
        /// The runner on the VM (1-based; `actions-runner-N` is N) whose page this is.
        var runner = 1
        /// The job the page belongs to, when the header names one: a new job on a runner starts its output afresh.
        var job: String?
        /// When the page's first line was written, from its timestamp.
        var began: Date?
        var text = ""
        /// The trailing line with no newline yet.
        var partial = ""
    }

    private struct State {
        var sections: [Section] = []
        /// Bytes received but not yet filed: a header (or marker) cut by the read boundary waits here.
        var pending = ""
    }

    private let state = Mutex(State())
    let limit: Int

    init(limit: Int = PipelineLogText.limit * 2) {
        self.limit = limit
    }

    /// Files a chunk of the tail stream.
    func append(_ chunk: String) {
        state.withLock { state in
            state.pending += chunk
            while true {
                guard let marker = state.pending.firstIndex(of: StepLogTail.marker) else {
                    Self.file(state.pending, into: &state)
                    state.pending = ""
                    break
                }
                let before = String(state.pending[..<marker])
                let afterMarker = state.pending.index(after: marker)
                guard let newline = state.pending[afterMarker...].firstIndex(of: "\n") else {
                    // Header cut by the read boundary: keep it (and what follows) for the next chunk.
                    Self.file(before, into: &state)
                    state.pending = String(state.pending[marker...])
                    break
                }
                Self.file(before, into: &state)
                let header = state.pending[afterMarker..<newline]
                if header.hasPrefix(StepLogTail.markerWord) {
                    // `<ordinal> [<runner> [<job>]]`; an older script sent the ordinal alone.
                    let fields = header.dropFirst(StepLogTail.markerWord.count).split(separator: " ")
                    if let ordinal = fields.first.flatMap({ Int($0) }) {
                        let runner = fields.count > 1 ? Int(fields[1]) ?? 1 : 1
                        let job = fields.count > 2 ? String(fields[2]) : nil
                        Self.open(ordinal: ordinal, runner: runner, job: job, into: &state)
                    }
                }
                state.pending = String(state.pending[state.pending.index(after: newline)...])
            }
            Self.trim(&state, limit: limit)
        }
    }

    /// Makes the page `ordinal` the one output goes to.
    private static func open(ordinal: Int, runner: Int, job: String?, into state: inout State) {
        if state.sections.last?.ordinal == ordinal { return }
        if let index = state.sections.firstIndex(where: { $0.ordinal == ordinal }) {
            // Output of an earlier page again: keep appending to it, as the latest.
            let section = state.sections.remove(at: index)
            state.sections.append(section)
            return
        }
        // A runner that starts another job leaves the previous job's output behind.
        if let job, let previous = state.sections.last(where: { $0.runner == runner })?.job, previous != job {
            state.sections.removeAll { $0.runner == runner }
        }
        state.sections.append(Section(ordinal: ordinal, runner: runner, job: job))
    }

    /// Output before the first header has no page to belong to and is dropped.
    private static func file(_ text: String, into state: inout State) {
        guard !text.isEmpty, !state.sections.isEmpty else { return }
        let last = state.sections.count - 1
        var lines = (state.sections[last].partial + text).components(separatedBy: "\n")
        state.sections[last].partial = lines.removeLast()
        for line in lines {
            if state.sections[last].began == nil { state.sections[last].began = Self.timestamp(of: line) }
            state.sections[last].text += Self.clean(line) + "\n"
        }
    }

    /// The UTC time a line starts with (`2026-12-01T10:00:00.1234567Z `), to the second.
    private static func timestamp(of line: String) -> Date? {
        guard line.count >= 20, let end = line.firstIndex(of: "Z"), end >= line.index(line.startIndex, offsetBy: 19)
        else { return nil }
        // A line that is not a timestamp just has no start time: the page is then kept, never hidden.
        return try? Date(String(line.prefix(19)) + "Z", strategy: .iso8601)
    }

    /// A line without the runner's leading timestamp, with secrets masked.
    private static func clean(_ line: String) -> String {
        var line = line
        if line.hasSuffix("\r") { line.removeLast() }
        if let range = line.range(of: #"^\d{4}-\d{2}-\d{2}T[\d:.]+Z "#, options: .regularExpression) {
            line.removeSubrange(range)
        }
        return LogRedactor.redact(line)
    }

    /// Bounds each runner's output to `limit`, so one chatty runner cannot push a quiet one's out.
    private static func trim(_ state: inout State, limit: Int) {
        func size(_ section: Section) -> Int { section.text.count + section.partial.count }
        for runner in Set(state.sections.map(\.runner)) {
            var total = state.sections.filter { $0.runner == runner }.reduce(0) { $0 + size($1) }
            while total > limit, let first = state.sections.firstIndex(where: { $0.runner == runner }),
                state.sections.filter({ $0.runner == runner }).count > 1
            {
                total -= size(state.sections.remove(at: first))
            }
            if total > limit, let only = state.sections.firstIndex(where: { $0.runner == runner }) {
                state.sections[only].text = String(
                    state.sections[only].text.suffix(max(0, limit - state.sections[only].partial.count)))
            }
        }
    }

    /// The output of one runner so far: its section running now (`currentOnly`) or every section in order; nil when
    /// empty. With no `runner`, the whole VM's: the section running now is the latest page of any runner.
    /// Pages that began before `since` are an earlier job's and are left out (a runner that has not written its new
    /// job's first page yet still holds the previous job's output).
    func text(runner: Int? = nil, since: Date? = nil, currentOnly: Bool) -> String? {
        state.withLock { state in
            let own = (runner.map { r in state.sections.filter { $0.runner == r } } ?? state.sections)
                .filter { section in
                    guard let since, let began = section.began else { return true }
                    return began >= since
                }
            let sections = currentOnly ? Array(own.suffix(1)) : own
            let text = sections.map { $0.text + $0.partial }.joined(separator: "\n")
            return text.isEmpty ? nil : text
        }
    }
}

/// Per-instance buffers.
final class GuestLogBuffers: Sendable {
    private let buffers = Mutex<[String: GuestLogBuffer]>([:])
    private let tails = Mutex<[String: Task<Void, Never>]>([:])

    /// The buffer for `id`, made on first use.
    func buffer(for id: String) -> GuestLogBuffer {
        buffers.withLock { buffers in
            if let existing = buffers[id] { return existing }
            let fresh = GuestLogBuffer()
            buffers[id] = fresh
            return fresh
        }
    }

    func existing(for id: String) -> GuestLogBuffer? { buffers.withLock { $0[id] } }

    /// Runs the instance's tail task for as long as the instance lives: a non-ephemeral runner serves many jobs, so
    /// nothing ends the stream until the instance is removed. A second start replaces the first.
    func startTail(for id: String, _ make: () -> Task<Void, Never>) {
        let task = make()
        let replaced = tails.withLock { $0.updateValue(task, forKey: id) }
        replaced?.cancel()
    }

    /// Stops the instance's tail and forgets its output.
    func remove(_ id: String) {
        buffers.withLock { _ = $0.removeValue(forKey: id) }
        let task = tails.withLock { $0.removeValue(forKey: id) }
        task?.cancel()
    }
}
