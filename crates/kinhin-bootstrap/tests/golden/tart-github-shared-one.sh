set -euo pipefail
cd ~/actions-runner

# Register (idempotent: remove stale config first).
if [ -f .runner ]; then
  ACTIONS_RUNNER_INPUT_TOKEN='REGTOKEN' ./config.sh remove >/dev/null 2>&1 || true
fi
ACTIONS_RUNNER_INPUT_TOKEN='REGTOKEN' ./config.sh --url 'https://github.com/acme/web' \
            --labels 'self-hosted,kinhin-docker' \
            --name 'kinhin-1' \
            --unattended \
            --replace \
            --ephemeral --work _work >/dev/null

# Start serving jobs, detached from this SSH session.
nohup ./run.sh > run.log 2>&1 &
echo "runner started"