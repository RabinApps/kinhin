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
    /// Introduces a new page file in the stream: `RS`, `KINHIN-STEP <ordinal>`, newline. Only the script writes RS
    /// (0x1E) into the stream: it deletes the byte from everything it copies out of a page file and keeps the
    /// header's fields to digits and letters, so a job that prints RS (or names a file with one) cannot forge a
    /// header. The job runs as the same user as the script and could still write a genuine page file of its own;
    /// what it cannot do is reach into a stream it does not write.
    static let marker: Character = "\u{1E}"
    static let markerWord = "KINHIN-STEP "
    /// How long the script runs before it exits on its own, in seconds.
    static let lifetime: TimeInterval = 6 * 3600

    /// Bash for the guest (Linux and macOS; no associative arrays, no GNU-only flags). Offsets live in a private
    /// temp directory so a page that grows is read from where it left off, and a deleted page is simply skipped. It
    /// exits on its own after six hours so an exec the host could not kill never lingers.
    static let script = body

    /// The script for a stream that follows an earlier one (a restart, or a retry after the transport failed): the
    /// pages already on disk are not read again from their start, only what is written from now on.
    static func script(resuming: Bool) -> String { resuming ? "RESUME=1\n" + body : body }

    private static let body = #"""
        d="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-steptail.XXXXXX")" || exit 0
        trap 'rm -rf "$d"' EXIT
        # `DEVICE:INODE:LINKS` of a name in this directory, not following a link, and of the file open as stdin.
        if stat -c %i / >/dev/null 2>&1; then
          named() { stat -c %d:%i:%h "./$1"; }
          opened() { stat -L -c %d:%i:%h /dev/fd/0; }
        else
          named() { stat -f %d:%i:%l "./$1"; }
          opened() { stat -f %d:%i:%l; }
        fi
        # Copies the bytes of page $1 from $2 to $3, after the header $4. The job can write in its agent's directory, and
        # this user can read more than the job can (another runner's directory, say), so a page must be a plain file of
        # that very directory. Both are held open before they are checked, so swapping in a link later gains nothing.
        page() (
          dir="${1%/*}"; name="${1##*/}"
          case "$dir" in */_diag/pages) sub=_diag/pages ;; *) sub=joblogs ;; esac
          agent="$(cd -P "${dir%/"$sub"}" && /bin/pwd -P)" || exit 1
          cd -P "$dir" && [ "$(/bin/pwd -P)" = "$agent/$sub" ] || exit 1
          exec < "./$name" || exit 1
          id="$(named "$name")"
          case "$id" in *:1) ;; *) exit 1 ;; esac
          [ "$id" = "$(opened)" ] || exit 1
          [ -z "$4" ] || printf '\036%s\n' "$4"
          tail -c +$(($2 + 1)) | head -c $(($3 - $2)) | LC_ALL=C tr -d '\036'
        ) 2>/dev/null
        n=0
        last=""
        pass=0
        while [ "$SECONDS" -lt 21600 ]; do
          for f in "$HOME"/actions-runner*/_diag/pages/*.log /opt/actions-runner*/_diag/pages/*.log \
                   "$HOME"/azure-agent/*/_diag/pages/*.log /opt/azure-agent/*/_diag/pages/*.log \
                   "$HOME"/azure-agents/*/_diag/pages/*.log /opt/azure-agents/*/_diag/pages/*.log \
                   "$HOME"/gitea-runner/run-*/joblogs/*.log /opt/gitea-runner/run-*/joblogs/*.log \
                   /opt/kinhin-runners/*/_diag/pages/*.log; do
            [ -f "$f" ] && [ ! -L "$f" ] || continue
            k="$(printf '%s' "$f" | tr '/ ' '__')"
            if [ ! -f "$d/$k.ord" ]; then
              n=$((n + 1))
              echo "$n" > "$d/$k.ord"
              if [ "${RESUME:-0}" = 1 ] && [ "$pass" = 0 ]; then
                wc -c < "$f" | tr -d ' ' > "$d/$k.off"
              else
                echo 0 > "$d/$k.off"
              fi
            fi
            off="$(cat "$d/$k.off")"
            size="$(wc -c < "$f" | tr -d ' ')"
            if [ "$size" -gt "$off" ]; then
              header=""
              # A header only when the file changes: one file's bytes stay contiguous, so a multi-byte
              # character split across two chunks is not cut by a header.
              if [ "$last" != "$f" ]; then
                # The runner (actions-runner is 1, actions-runner-N is N, an Azure agent <name>-rN is N; anything
                # else 1) and the job the page belongs to (the page's name up to the first underscore: the job's timeline id), so several
                # runners on one VM, and the successive jobs of a non-ephemeral runner, stay apart.
                case "$f" in
                  */actions-runner-[0-9]*/*) r="${f#*/actions-runner-}"; r="${r%%/*}" ;;
                  */azure-agent*/*-r[0-9]*/_diag/*)
                    r="${f%/_diag/*}"; r="${r##*-r}" ;;
                  *) r=1 ;;
                esac
                # A directory or file name is the job's to choose: only digits (and letters, dashes, dots for the
                # job id) go into the header, never a space, newline or RS that could start another header.
                case "$r" in ""|*[!0-9]*) r=1 ;; esac
                b="${f##*/}"; b="${b%.log}"; b="${b%%_*}"
                b="$(printf '%s' "$b" | LC_ALL=C tr -cd 'A-Za-z0-9.-' | LC_ALL=C cut -c1-64)"
                [ -n "$b" ] || b=x
                header="$(printf 'KINHIN-STEP %s %s %s' "$(cat "$d/$k.ord")" "$r" "$b")"
              fi
              if page "$f" "$off" "$size" "$header"; then
                last="$f"
                echo "$size" > "$d/$k.off"
              fi
            fi
          done
          pass=1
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
        // The stream is meant to run for the instance's whole life: the script exits on its own after six hours, and
        // a transport failure (a dropped SSH session, a restarting daemon) is not the end of the instance. So a
        // stream that ends is started again, with a growing pause so a dead instance is not hammered. Only the
        // task's cancellation (the instance is removed or handed over) or a runtime without a stream stops it.
        var delay = Duration.seconds(5)
        var resuming = false
        while !Task.isCancelled {
            Log.info(id, "streaming live step output")
            buffer.beginStream()
            let began = Date()
            do {
                try await streamExec(
                    id, ip: ip, StepLogTail.script(resuming: resuming), timeout: StepLogTail.lifetime + 60
                ) { buffer.append($0) }
                Log.info(id, "live step output stream ended")
            } catch is CancellationError {
                return
            } catch StepLogStreamError.unsupported {
                Log.info(id, "live step output is not available on this runtime; the forge's log is used")
                return
            } catch {
                // Info, not debug: this is why the pipeline pane shows no output for a running job.
                Log.info(id, "live step output ended: \(error.localizedDescription); retrying")
            }
            resuming = true
            // A stream that ran a while was healthy: its end is not a failure to back off from.
            if Date().timeIntervalSince(began) >= 60 { delay = .seconds(5) }
            do { try await Task.sleep(for: delay) } catch { return }
            delay = min(delay * 2, .seconds(60))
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
        /// Which stream wrote it: a restarted stream numbers its pages from 1 again, so an ordinal alone is not
        /// an identity.
        var stream = 0
        /// The runner on the VM (1-based; `actions-runner-N` is N) whose page this is.
        var runner = 1
        /// The job the page belongs to, when the header names one: a new job on a runner starts its output afresh.
        var job: String?
        /// When output last reached this page, by the host's clock (the guest's can differ from the forge's).
        var updated = Date.distantPast
        var text = ""
        /// The trailing line with no newline yet.
        var partial = ""
    }

    /// The longest header the script writes (`KINHIN-STEP <ordinal> <runner> <job>`) is under a hundred characters.
    /// An RS followed by more than this with no newline is not a header, so it is output, not something to wait on.
    static let maxHeader = 256
    /// The longest unfinished line held. A line past it is filed as it stands, so a job printing a never-ending
    /// line (no newline) cannot grow the buffer without bound.
    static let maxLine = 16 * 1024

    private struct State {
        var sections: [Section] = []
        var stream = 0
        /// Bytes received but not yet filed: a header (or marker) cut by the read boundary waits here.
        var pending = ""
    }

    private let state = Mutex(State())
    let limit: Int
    private let now: @Sendable () -> Date

    init(limit: Int = PipelineLogText.limit * 2, now: @escaping @Sendable () -> Date = { Date() }) {
        self.limit = limit
        self.now = now
    }

    /// A new tail stream is about to write: its page numbers are its own.
    func beginStream() {
        state.withLock { state in
            state.stream += 1
            // Bytes of the earlier stream that never completed a header must not be read into the new stream's first.
            state.pending = ""
        }
    }

    /// Files a chunk of the tail stream.
    func append(_ chunk: String) {
        let stamp = now()
        state.withLock { state in
            state.pending += chunk
            while true {
                guard let marker = state.pending.firstIndex(of: StepLogTail.marker) else {
                    Self.file(state.pending, at: stamp, into: &state)
                    state.pending = ""
                    break
                }
                let before = String(state.pending[..<marker])
                let afterMarker = state.pending.index(after: marker)
                guard let newline = state.pending[afterMarker...].firstIndex(of: "\n") else {
                    Self.file(before, at: stamp, into: &state)
                    guard state.pending.distance(from: afterMarker, to: state.pending.endIndex) <= Self.maxHeader
                    else {
                        // Too long to be a header (the script never sends one): the byte is output, not a marker.
                        state.pending = String(state.pending[afterMarker...])
                        continue
                    }
                    // Header cut by the read boundary: keep it (and what follows) for the next chunk.
                    state.pending = String(state.pending[marker...])
                    break
                }
                Self.file(before, at: stamp, into: &state)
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
        let stream = state.stream
        if let last = state.sections.last, last.ordinal == ordinal, last.stream == stream { return }
        if let index = state.sections.firstIndex(where: { $0.ordinal == ordinal && $0.stream == stream }) {
            // Output of an earlier page again: keep appending to it, as the latest.
            let section = state.sections.remove(at: index)
            state.sections.append(section)
            return
        }
        // A runner that starts another job leaves the previous job's output behind.
        if let job, let previous = state.sections.last(where: { $0.runner == runner })?.job, previous != job {
            state.sections.removeAll { $0.runner == runner }
        }
        state.sections.append(Section(ordinal: ordinal, stream: stream, runner: runner, job: job))
    }

    /// Output before the first header has no page to belong to and is dropped.
    private static func file(_ text: String, at now: Date, into state: inout State) {
        guard !text.isEmpty, !state.sections.isEmpty else { return }
        let last = state.sections.count - 1
        var lines = (state.sections[last].partial + text).components(separatedBy: "\n")
        state.sections[last].partial = lines.removeLast()
        for line in lines {
            state.sections[last].text += Self.clean(line) + "\n"
        }
        // A line that never ends is filed in pieces rather than held whole.
        while state.sections[last].partial.count > maxLine {
            let piece = String(state.sections[last].partial.prefix(maxLine))
            state.sections[last].partial = String(state.sections[last].partial.dropFirst(maxLine))
            state.sections[last].text += Self.clean(piece) + "\n"
        }
        state.sections[last].updated = now
    }

    /// A line without the runner's leading timestamp, with secrets masked.
    private static func clean(_ line: String) -> String {
        var line = line
        if line.hasSuffix("\r") { line.removeLast() }
        if let range = line.range(of: #"^\d{4}-\d{2}-\d{2}T[\d:.]+Z "#, options: .regularExpression) {
            line.removeSubrange(range)
        }
        // NUL, the other C0 controls (bar tab, CR and ESC, which the display's escape cleaning handles) and the C1
        // controls (one of which, 0x9B, is a CSI on its own) mean nothing in a log and can confuse a terminal. A carriage return stays: progress bars rewrite their line with it.
        line.unicodeScalars.removeAll { scalar in
            let value = scalar.value
            return (value < 0x20 && value != 0x09 && value != 0x0D && value != 0x1B) || value == 0x7F
                || (0x80...0x9F).contains(value)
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
    /// Pages last written before `since` are an earlier job's and are left out (a runner that has not written its
    /// new job's first page yet still holds the previous job's output). A page is only ever written while its job
    /// runs, so by the host's clock an earlier job's last write precedes the next job's start.
    func text(runner: Int? = nil, since: Date? = nil, currentOnly: Bool) -> String? {
        state.withLock { state in
            let own = (runner.map { r in state.sections.filter { $0.runner == r } } ?? state.sections)
                .filter { section in since.map { section.updated >= $0 } ?? true }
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

    /// Stops every instance's tail, for an engine that hands its instances to a replacement (which starts its own).
    func cancelAllTails() {
        let all = tails.withLock { tails -> [Task<Void, Never>] in
            defer { tails.removeAll() }
            return Array(tails.values)
        }
        for task in all { task.cancel() }
    }

    /// Stops the instance's tail and forgets its output.
    func remove(_ id: String) {
        buffers.withLock { _ = $0.removeValue(forKey: id) }
        let task = tails.withLock { $0.removeValue(forKey: id) }
        task?.cancel()
    }
}
