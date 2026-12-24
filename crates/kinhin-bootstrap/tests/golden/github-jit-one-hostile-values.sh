set -euo pipefail
# Containers run as root, which the runner refuses ("Must not run interactively
# with sudo") unless allowed.
export RUNNER_ALLOW_RUNASROOT=1
mkdir -p '/opt/actions-runner'
cd '/opt/actions-runner'
if [ ! -x ./config.sh ]; then
  cp -a /opt/actions-runner/. . 2>/dev/null || true
fi
(umask 077; rm -f .kinhin-jitconfig && printf '%s' 'tok'\''en$(id)`id`"\' > .kinhin-jitconfig)
nohup sh -c 'ACTIONS_RUNNER_INPUT_JITCONFIG="$(cat "$1")"; export ACTIONS_RUNNER_INPUT_JITCONFIG; rm -f "$1"; exec ./run.sh > run.log 2>&1 </dev/null' sh .kinhin-jitconfig >/dev/null 2>&1 </dev/null &
runner_pid=$!
mkdir -p '/var/run'; echo $! > '/var/run/kinhin-kinhin-1-r1.pid'
# A runner that dies at once (bad config, job already cancelled) must fail
# registration with its own output, not look started.
sleep 2
if ! kill -0 "$runner_pid" 2>/dev/null; then
  echo "runner exited immediately:"
  tail -n 20 run.log
  exit 1
fi
echo "runner started"