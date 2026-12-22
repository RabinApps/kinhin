import Foundation

// MARK: - Holding an Azure job until its agent is closed (`isolation: strict`)

extension RunnerBootstrap {
    /// Where the guest's one agent says it holds a job (`held`) and the host lets it go (`released`). Nothing a job
    /// controls runs in the guest before that, so nothing else writes here.
    static let azureHoldDirectory = "/tmp/kinhin-job-hold"

    /// Exit code of `azureReleaseScript` when the agent does not hold its job.
    static let azureNotHeldExit: Int32 = 3

    /// Puts `azureHoldingWorker` in front of the worker in the current directory's agent. The real one stays in `bin`:
    /// it finds its libraries beside itself.
    static let azureHoldSetup = """
        rm -rf \(azureHoldDirectory)
        mkdir -m 0700 \(azureHoldDirectory)
        mv bin/Agent.Worker bin/Agent.Worker.real
        cat > bin/Agent.Worker <<'KINHIN_HOLD'
        \(azureHoldingWorker)
        KINHIN_HOLD
        chmod 0755 bin/Agent.Worker
        """

    /// Stands in for `bin/Agent.Worker`, which the listener starts once per job with the pipes to it as arguments. It
    /// waits until the host has disabled the agent, then becomes the real worker. The listener renews the job's lock
    /// meanwhile and has the job's message waiting in the pipe, secrets included: nothing here reads it. It gives up
    /// before the listener does (`VSTS_AGENT_CHANNEL_TIMEOUT`), and the job then fails without having run.
    static let azureHoldingWorker = """
        #!/bin/bash
        hold=\(azureHoldDirectory)
        if [ ! -e "$hold/released" ]; then
          : > "$hold/held" || exit 1
          SECONDS=0
          until [ -e "$hold/released" ]; do
            [ "$SECONDS" -lt "${KINHIN_HOLD_SECONDS:-270}" ] || exit 1
            sleep 0.2
          done
        fi
        exec "${0%/*}/Agent.Worker.real" "$@"
        """

    /// Starts the agent for its one job. Not through `run.sh`: that starts the agent again after a self-update, which
    /// replaces `bin` and the holding worker with it. The variable that turns updates off has a dot in its name, so
    /// only `env` can set it. 300 seconds is the longest the listener waits for its worker.
    static let azureHeldRun =
        "exec env agent.disableupdate=1 VSTS_AGENT_CHANNEL_TIMEOUT=300 ./bin/Agent.Listener run --once < /dev/null"

    /// Lets the held job go. Waits for the worker to start, which follows the job's assignment by a few seconds, and
    /// exits with `azureNotHeldExit` when it does not: that agent may be running its job unheld.
    static let azureReleaseScript = """
        hold=\(azureHoldDirectory)
        SECONDS=0
        until [ -e "$hold/released" ]; do
          if [ -e "$hold/held" ]; then : > "$hold/released"; exit; fi
          [ "$SECONDS" -lt "${KINHIN_HOLD_SECONDS:-60}" ] || exit \(azureNotHeldExit)
          sleep 0.2
        done
        """
}
