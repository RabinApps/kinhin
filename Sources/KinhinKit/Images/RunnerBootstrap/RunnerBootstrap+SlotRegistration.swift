// MARK: - Per-slot registration in a multi-runner guest

/// One runner's failed `config.sh` must not cost the others (they all run in one `set -e` script): the slot is
/// reported on stderr, skipped and never started, and the script fails only when no slot registered.
/// `FleetEngine.awaitRunnerExit` then stops waiting for the skipped slot at the registration deadline.
extension RunnerBootstrap {
    /// Starts the stderr line for a skipped slot; the engine looks for it to log a script that otherwise succeeded.
    static let skippedSlotNote = "kinhin: skipping runner"

    /// Runs `register` for slot `index`. On success sets `runner_slot_<index>` and runs `registered`.
    static func slotRegistrationScript(
        index: Int, runnerName: String, register: String, registered: String = ""
    ) -> String {
        let note = ShellWord.singleQuoted("\(skippedSlotNote) \(runnerName): config.sh failed with exit ")
        return """
            runner_slot_\(index)=
            if \(register); then
              runner_slot_\(index)=1
              \(registered)
            else
              echo \(note)"$?" >&2
            fi
            """
    }

    /// Stops the script when every slot was skipped.
    static func noSlotRegisteredScript(runnerCount: Int) -> String {
        let flags = (1...runnerCount).map { "$runner_slot_\($0)" }.joined()
        return """
            if [ -z "\(flags)" ]; then
              echo "kinhin: every runner failed to register" >&2
              exit 1
            fi
            """
    }

    /// Runs `start` for slot `index` only when it registered.
    static func slotStartScript(index: Int, start: String) -> String {
        """
        if [ -n "$runner_slot_\(index)" ]; then
          runners_started=$((runners_started + 1))
          \(start)
        fi

        """
    }
}
