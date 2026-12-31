set -euo pipefail
# Containers run as root, which the runner refuses ("Must not run interactively
# with sudo") unless allowed.
export RUNNER_ALLOW_RUNASROOT=1
mkdir -p '/opt/actions-runner'
cd '/opt/actions-runner'
if [ ! -x ./config.sh ]; then
  cp -a /opt/actions-runner/. . 2>/dev/null || true
fi
(umask 077; rm -f .kinhin-jitconfig && printf '%s' {{config}} > .kinhin-jitconfig)
{{before}}nohup sh -c {{run}} sh .kinhin-jitconfig >/dev/null 2>&1 </dev/null{{after}} &
runner_pid=$!
mkdir -p '/var/run'; echo $! > {{pid_file}}
# A runner that dies at once (bad config, job already cancelled) must fail
# registration with its own output, not look started.
sleep 2
if ! kill -0 "$runner_pid" 2>/dev/null; then
  echo "runner exited immediately:"
  tail -n 20 run.log
  exit 1
fi
echo "runner started"
