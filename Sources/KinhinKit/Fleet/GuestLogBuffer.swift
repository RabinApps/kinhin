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
                printf '\036KINHIN-STEP %s\n' "$(cat "$d/$k.ord")"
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
        do {
            try await streamExec(id, ip: ip, StepLogTail.script, timeout: 6 * 3600 + 60) { buffer.append($0) }
        } catch is CancellationError {
            return
        } catch StepLogStreamError.unsupported {
            return
        } catch {
            Log.debug(id, "live step output ended: \(error.localizedDescription)")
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
                if header.hasPrefix(StepLogTail.markerWord),
                    let ordinal = Int(header.dropFirst(StepLogTail.markerWord.count))
                {
                    if state.sections.last?.ordinal != ordinal {
                        if let index = state.sections.firstIndex(where: { $0.ordinal == ordinal }) {
                            // Output of an earlier page again: keep appending to it, as the latest.
                            let section = state.sections.remove(at: index)
                            state.sections.append(section)
                        } else {
                            state.sections.append(Section(ordinal: ordinal))
                        }
                    }
                }
                state.pending = String(state.pending[state.pending.index(after: newline)...])
            }
            Self.trim(&state, limit: limit)
        }
    }

    /// Output before the first header has no page to belong to and is dropped.
    private static func file(_ text: String, into state: inout State) {
        guard !text.isEmpty, !state.sections.isEmpty else { return }
        let last = state.sections.count - 1
        var lines = (state.sections[last].partial + text).components(separatedBy: "\n")
        state.sections[last].partial = lines.removeLast()
        for line in lines {
            state.sections[last].text += Self.clean(line) + "\n"
        }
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

    private static func trim(_ state: inout State, limit: Int) {
        var total = state.sections.reduce(0) { $0 + $1.text.count + $1.partial.count }
        while total > limit, state.sections.count > 1 {
            total -= state.sections.removeFirst().text.count
        }
        if total > limit, var only = state.sections.first {
            only.text = String(only.text.suffix(max(0, limit - only.partial.count)))
            state.sections[0] = only
        }
    }

    /// The output so far: the section running now (`currentOnly`) or every section in order; nil when empty.
    func text(currentOnly: Bool) -> String? {
        state.withLock { state in
            let sections = currentOnly ? Array(state.sections.suffix(1)) : state.sections
            let text = sections.map { $0.text + $0.partial }.joined(separator: "\n")
            return text.isEmpty ? nil : text
        }
    }
}

/// Per-instance buffers.
final class GuestLogBuffers: Sendable {
    private let buffers = Mutex<[String: GuestLogBuffer]>([:])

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

    func remove(_ id: String) { buffers.withLock { _ = $0.removeValue(forKey: id) } }
}
