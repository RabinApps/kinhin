
set -euo pipefail
# Containers run as root, which the runner refuses unless allowed.
export RUNNER_ALLOW_RUNASROOT=1
# An agent left from an earlier registration (this container is being registered again) would hold
# the runner's session and make the new one fail to connect.
{{stop_agent}}
stop_agent 'Runner.Listener'

# GitHub runner 1 of 1
mkdir -p "/opt/actions-runner"
cd "/opt/actions-runner"
if [ ! -x ./config.sh ]; then
  cp -a /opt/actions-runner/. "/opt/actions-runner" 2>/dev/null || true
fi
if [ -f .runner ]; then
  ACTIONS_RUNNER_INPUT_TOKEN={{token}} ./config.sh remove >/dev/null 2>&1 || true
fi
ACTIONS_RUNNER_INPUT_TOKEN={{token}} ./config.sh --url {{url}} \
            --labels {{labels}} \
            --name {{name}} \
            --unattended \
            --replace \
            {{ephemeral}}--work /opt/work-1 >/dev/null
nohup ./run.sh > run-1.log 2>&1 < /dev/null &
