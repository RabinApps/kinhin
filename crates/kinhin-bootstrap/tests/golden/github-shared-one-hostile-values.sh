
set -euo pipefail
# Containers run as root, which the runner refuses unless allowed.
export RUNNER_ALLOW_RUNASROOT=1
# An agent left from an earlier registration (this container is being registered again) would hold
# the runner's session and make the new one fail to connect.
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
stop_agent 'Runner.Listener'

# GitHub runner 1 of 1
mkdir -p "/opt/actions-runner"
cd "/opt/actions-runner"
if [ ! -x ./config.sh ]; then
  cp -a /opt/actions-runner/. "/opt/actions-runner" 2>/dev/null || true
fi
if [ -f .runner ]; then
  ACTIONS_RUNNER_INPUT_TOKEN='tok'\''en$(id)`id`"\' ./config.sh remove >/dev/null 2>&1 || true
fi
ACTIONS_RUNNER_INPUT_TOKEN='tok'\''en$(id)`id`"\' ./config.sh --url 'https://gitea.example.com/it'\''s $(touch pwned)' \
            --labels 'x y,a'\''b;{{token}},é🙂
line2,$HOME:host' \
            --name 'kinhin-1' \
            --unattended \
            --replace \
            --ephemeral --work /opt/work-1 >/dev/null
nohup ./run.sh > run-1.log 2>&1 < /dev/null &
