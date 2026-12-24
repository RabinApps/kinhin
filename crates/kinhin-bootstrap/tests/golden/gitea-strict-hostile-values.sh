set -euo pipefail
# A daemon left from an earlier registration would keep running beside the new one.
stop_signal() {
  kill "$1" 2>/dev/null && return 0
  [ "$(id -u)" -ne 0 ] || return 1
  sudo -n kill "$1" 2>/dev/null
}
stop_agent() {
  [ -d /proc/self ] || return 0
  wanted="$1"
  shift
  wanted_args="$*"
  for attempt in 1 2 3 4 5 6; do
    found=""
    for dir in /proc/[0-9]*; do
      pid="${dir#/proc/}"
      [ "$pid" != "$$" ] || continue
      line=$(tr '\0' ' ' < "$dir/cmdline" 2>/dev/null) || continue
      first="${line%% *}"
      [ "${first##*/}" = "$wanted" ] || continue
      rest="${line#"$first"}"
      if [ -n "$wanted_args" ]; then
        case "$rest" in
          " $wanted_args"|" $wanted_args "*) ;;
          *) continue ;;
        esac
      fi
      found=1
      stop_signal "$pid" || true
    done
    [ -n "$found" ] || return 0
    # The sixth pass is a last scan after the fifth wait, so an agent that exits in it is not reported.
    [ "$attempt" = 6 ] || sleep 1
  done
  echo "an earlier $wanted $wanted_args is still running" >&2
  return 1
}
stop_agent 'gitea-runner' 'daemon'

# Gitea/Forgejo runner 1 of 1
mkdir -p "/opt/gitea-runner/run-1"
cd "/opt/gitea-runner/run-1"
rm -rf .runner
kinhin_one_job_fallback=0
(umask 077; printf '%s' 'tok'\''en$(id)`id`"\' > .kinhin-token)
kinhin_register="$("/opt/gitea-runner/gitea-runner" register --no-interactive --ephemeral \
    --instance 'https://gitea.example.com/it'\''s $(touch pwned)' \
    --token-file .kinhin-token \
    --labels 'x y:host,a'\''b;{{token}}:host,é🙂
line2:host,$HOME:host' \
    --name 'kinhin-1' 2>&1)" || { printf '%s\n' "$kinhin_register" >&2; exit 1; }
case "$kinhin_register" in
  *'cannot register new runner as ephemeral'*) kinhin_one_job_fallback=1 ;;
esac
rm -f .kinhin-token
# Keep a copy of each task's log in joblogs/ as the job runs: the Gitea API has no log, and kinhin
# streams these files into the pipeline view.
mkdir -p joblogs
printf 'log:\n  job:\n    dir: "%s/joblogs"\n' "$PWD" > config.yaml
# isolation: strict keeps this runner's credential from its job (RunnerBootstrap+GiteaCredential.swift).
kinhin_reg="$(cat .runner)"
rm -f .runner
mkfifo -m 600 .runner
nohup "/opt/gitea-runner/gitea-runner" daemon --once --config config.yaml > daemon.log 2>&1 < /dev/null &
kinhin_daemon=$!
kinhin_waited=0
while kill -0 "$kinhin_daemon" 2>/dev/null && cat "/proc/$kinhin_daemon/environ" >/dev/null 2>&1 \
  && [ "$kinhin_waited" -lt 100 ]; do
  sleep 0.1
  kinhin_waited=$((kinhin_waited + 1))
done
if ! kill -0 "$kinhin_daemon" 2>/dev/null; then
  rm -f .runner
  echo "kinhin: gitea-runner exited during start-up:" >&2
  tail -n 20 daemon.log >&2 || true
  exit 1
fi
if cat "/proc/$kinhin_daemon/environ" >/dev/null 2>&1; then
  if [ "$kinhin_one_job_fallback" = 1 ]; then
    kill -9 "$kinhin_daemon" 2>/dev/null || true
    rm -f .runner
    echo 'kinhin: isolation: strict starts no runner here: this server ignores --ephemeral, and the job could read the runner'\''s credential from its memory because this image'\''s gitea-runner was not built by this kinhin; run kinhin image prepare again, upgrade the server (Gitea 1.24+, Forgejo 15+) or set isolation: shared' >&2
    exit 1
  fi
  echo "kinhin: warning: this image's gitea-runner is readable by its job; run kinhin image prepare again" >&2
fi
# The last step: a job may start once the daemon has its registration.
( printf '%s' "$kinhin_reg" > .runner ) &
kinhin_feed=$!
unset kinhin_reg
kinhin_waited=0
while kill -0 "$kinhin_feed" 2>/dev/null; do
  if [ "$kinhin_waited" -ge 600 ] || ! kill -0 "$kinhin_daemon" 2>/dev/null; then
    kill "$kinhin_feed" 2>/dev/null || true
    kill -9 "$kinhin_daemon" 2>/dev/null || true
    rm -f .runner
    echo "kinhin: gitea-runner did not read its registration:" >&2
    tail -n 20 daemon.log >&2 || true
    exit 1
  fi
  sleep 0.1
  kinhin_waited=$((kinhin_waited + 1))
done
rm -f .runner
mkdir -m 000 .runner
