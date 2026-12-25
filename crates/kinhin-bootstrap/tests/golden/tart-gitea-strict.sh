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
mkdir -p "$HOME/gitea-runner/run-1"
cd "$HOME/gitea-runner/run-1"
rm -f .runner
(umask 077; printf '%s' 'REGTOKEN' > .kinhin-token)
kinhin_register="$("$HOME/gitea-runner/gitea-runner" register --no-interactive --ephemeral \
    --instance 'https://gitea.example.com' \
    --token-file .kinhin-token \
    --labels 'kinhin-linux,ubuntu:docker://node:20' \
    --name 'kinhin-1' 2>&1)" || { printf '%s\n' "$kinhin_register" >&2; exit 1; }
case "$kinhin_register" in
  *'cannot register new runner as ephemeral'*) echo 'kinhin: isolation: strict starts no runner here: this server did not register the runner as ephemeral (needs Gitea 1.24+ or Forgejo 15+), so job code could use the runner'\''s credentials to fetch more jobs; upgrade the server or set isolation: shared' >&2; exit 1 ;;
esac
rm -f .kinhin-token
# Keep a copy of each task's log in joblogs/ as the job runs: the Gitea API has no log, and kinhin
# streams these files into the pipeline view.
mkdir -p joblogs
printf 'log:\n  job:\n    dir: "%s/joblogs"\n' "$PWD" > config.yaml
nohup "$HOME/gitea-runner/gitea-runner" daemon --config config.yaml > daemon.log 2>&1 < /dev/null &
