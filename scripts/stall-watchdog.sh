#!/bin/bash
# Fail a command that stops producing output, and say what it was blocked on.
#
# The fleet's Swift test job freezes silently now and then: the log streams to some test index, then nothing for
# half an hour until GitHub's step timeout kills the job, which ends without naming the test or frame that hung.
# This wraps the command, watches its log for growth, and on a stall prints the process list and a `sample`
# backtrace of the busiest processes before killing the run, so the failure itself carries the diagnosis.
#
#   scripts/stall-watchdog.sh --log <file> --stall 600 [--interval 15] -- <command> [args...]
#
#   --log <file>      log the command's combined output is written to (the file the warnings scan then reads;
#                     created or truncated first, and also streamed to this script's stdout as it is written)
#   --stall <secs>    how long the log may go without growing before the run is treated as hung (default 600)
#   --interval <secs> how often the log is checked (default 15)
#
# Exit status is the command's own, or 124 when the watchdog killed a stalled run (the same status as timeout(1)).
# A stall is measured by log growth, not by wall time, so a slow-but-progressing run is never killed.

set -uo pipefail

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
}

log=""
stall=600
interval=15
while [[ $# -gt 0 ]]; do
  case "$1" in
    --log) log="${2:-}"; shift 2 ;;
    --stall) stall="${2:-}"; shift 2 ;;
    --interval) interval="${2:-}"; shift 2 ;;
    --) shift; break ;;
    -h|--help) usage; exit 0 ;;
    *) echo "stall-watchdog: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ -z "$log" || $# -eq 0 ]]; then
  echo "stall-watchdog: --log <file> and a command after -- are required" >&2
  usage >&2
  exit 2
fi
for value in "$stall" "$interval"; do
  if ! [[ "$value" =~ ^[0-9]+$ ]] || [[ "$value" -lt 1 ]]; then
    echo "stall-watchdog: --stall and --interval take a positive number of seconds" >&2
    exit 2
  fi
done

mkdir -p "$(dirname "$log")"
: > "$log"

# Every descendant of <root> as a list of pids, via awk so this works with the bash 3.2 macOS ships.
descendants() {
  ps -Ao pid=,ppid= | awk -v root="$1" '
    { kids[$2] = kids[$2] " " $1 }
    END {
      frontier = root
      while (frontier != "") {
        queued = ""
        n = split(frontier, layer, " ")
        for (i = 1; i <= n; i++) {
          m = split(kids[layer[i]], children, " ")
          for (j = 1; j <= m; j++) {
            if (children[j] != "") { print children[j]; queued = queued " " children[j] }
          }
        }
        frontier = queued
      }
    }'
}

report_stall() {
  local stalled="$1" pid pids table seen=" " sampled=0
  echo "::error::no output for ${stalled}s (watchdog limit ${stall}s): the run is stalled, dumping its processes and stacks"
  echo "--- processes ---"
  ps -Ao pid,ppid,pgid,pcpu,rss,etime,stat,command || true
  echo "--- stacks (sample 1s) ---"
  pids=$(descendants "$runner_pid")
  if [[ -z "$pids" ]]; then
    echo "no live descendants to sample"
    return 0
  fi
  if ! command -v sample >/dev/null 2>&1; then
    echo "sample(1) is unavailable; the process list above is all there is"
    return 0
  fi
  # shellcheck disable=SC2086
  table=$(ps -o pid= -o pcpu= -o command= -p $pids)
  # The test runner first: a hung suite is normally blocked inside it and idle, so picking by CPU alone would
  # sample an incidental busy helper instead. Everything else follows, busiest first.
  for pid in \
    $(printf '%s\n' "$table" | grep -Ei 'xctest|packagetests|swift-testing|swift test|swift-package|trimtest' | awk '{ print $1 }') \
    $(printf '%s\n' "$table" | sort -k2 -nr | awk '{ print $1 }'); do
    [[ "$sampled" -ge 3 ]] && break
    case "$seen" in *" $pid "*) continue ;; esac
    seen="$seen$pid "
    echo "--- pid ${pid} ---"
    sample "$pid" 1 1 2>&1 | head -n 120
    sampled=$((sampled + 1))
  done
}

# Its own process group, so a stall can take down tee, the runner and every test process with it.
set -m
( "$@" 2>&1 | tee "$log" ) &
runner_pid=$!
set +m

last_size=""
last_change=$SECONDS
while kill -0 "$runner_pid" 2>/dev/null; do
  sleep "$interval"
  kill -0 "$runner_pid" 2>/dev/null || break
  size=$(wc -c < "$log" 2>/dev/null | tr -d ' ')
  size=${size:-0}
  if [[ "$size" != "$last_size" ]]; then
    last_size="$size"
    last_change=$SECONDS
    continue
  fi
  stalled=$(( SECONDS - last_change ))
  [[ "$stalled" -lt "$stall" ]] && continue
  report_stall "$stalled"
  # The process group catches tee and trimtest, but swift-package puts its test runners in their own groups (the
  # observed freeze left xctest processes behind), so name the descendants too and take them down by pid.
  pids=$(descendants "$runner_pid")
  # shellcheck disable=SC2086
  kill -s TERM -- "-$runner_pid" ${pids:-} 2>/dev/null || kill -s TERM "$runner_pid" 2>/dev/null
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    alive=0
    for pid in $pids; do kill -0 "$pid" 2>/dev/null && alive=1 && break; done
    kill -0 "$runner_pid" 2>/dev/null && alive=1
    [[ "$alive" -eq 0 ]] && break
    sleep 1
  done
  # shellcheck disable=SC2086
  kill -s KILL -- "-$runner_pid" ${pids:-} 2>/dev/null || kill -s KILL "$runner_pid" 2>/dev/null
  wait "$runner_pid" 2>/dev/null
  echo "::error::killed the stalled run after ${stalled}s without output"
  exit 124
done

wait "$runner_pid"
exit $?
