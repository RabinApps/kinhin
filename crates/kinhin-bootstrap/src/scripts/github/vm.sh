set -euo pipefail
cd ~/actions-runner

# Register (idempotent: remove stale config first).
if [ -f .runner ]; then
  ACTIONS_RUNNER_INPUT_TOKEN={{token}} ./config.sh remove >/dev/null 2>&1 || true
fi
ACTIONS_RUNNER_INPUT_TOKEN={{token}} ./config.sh --url {{url}} \
            --labels {{labels}} \
            --name {{name}} \
            --unattended \
            --replace \
            {{ephemeral}}--work _work >/dev/null

# Start serving jobs, detached from this SSH session.
nohup ./run.sh > run.log 2>&1 &
echo "runner started"
