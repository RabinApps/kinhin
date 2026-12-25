#!/bin/bash
# Remove what an interrupted end-to-end run leaves behind: kinhin daemons the suite started, forge and runner
# containers and images it created, its /tmp/ke2e-* sandboxes, and what it made on a hosted forge (pipelines, files,
# runners). A run records the last kind in ~/Library/Caches/kinhin-e2e as it makes them, and removing them needs that
# forge's KINHIN_E2E_* variables; without them the record stays for the next sweep. Safe to run any time; it does nothing while a run is active,
# and it only touches things the suite created (sandboxes named ke2e-*, containers named ke2e-* or built from a
# ke2e-* image), never a real fleet.
#
#   scripts/e2e-sweep.sh           sweep
#   scripts/e2e-sweep.sh --force   sweep even if a run looks active
#   scripts/e2e-sweep.sh --remote-all
#                                  also remove everything in the Azure DevOps test project and pool that carries the
#                                  suite's names, recorded or not. It would break a run on another machine.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"

if [ "${1:-}" != "--force" ] && pgrep -f "E2ETests.xctest" >/dev/null 2>&1; then
  echo "e2e-sweep: a run is active; nothing swept (use --force to override)"
  exit 0
fi

swept=0
# Host-lane runner agents live in a sandbox (/tmp/ke2e-<id>/host-runner/...), so their command lines name it.
pkill -f "/ke2e-[a-z0-9]*/host-runner/" 2>/dev/null
for dir in /tmp/ke2e-*; do
  [ -d "$dir" ] || continue
  if [ -f "$dir/daemon.pid" ]; then
    pid="$(cat "$dir/daemon.pid" 2>/dev/null)"
    # Only a kinhin daemon, never a recycled pid.
    if [ -n "$pid" ] && ps -p "$pid" -o command= 2>/dev/null | grep -q "kinhin daemon"; then
      kill "$pid" 2>/dev/null
      sleep 1
      kill -9 "$pid" 2>/dev/null
      swept=$((swept + 1))
    fi
  fi
done

# After the daemons too: the helper of a runner outside its VM outlives them, and would start another VM.
if pkill -f "__outside-runner /.*/ke2e-[a-z0-9]*/outside-runners/" 2>/dev/null; then
  for _ in $(seq 1 60); do
    pgrep -f "__outside-runner /.*/ke2e-[a-z0-9]*/outside-runners/" >/dev/null 2>&1 || break
    sleep 0.5
  done
fi

# After the daemons, which would register new runners, and before the sandboxes, whose logs name the runners they had.
ledger="${KINHIN_E2E_LEDGER_DIR:-$HOME/Library/Caches/kinhin-e2e}"
remote=0
if [ "${1:-}" = "--remote-all" ] || ls "$ledger"/*.json >/dev/null 2>&1; then
  cleanup="$root/Tests/E2E/.build/debug/e2e-cleanup"
  [ -x "$cleanup" ] || swift build --package-path "$root/Tests/E2E" --product e2e-cleanup >/dev/null
  if [ "${1:-}" = "--remote-all" ]; then "$cleanup" --all; else "$cleanup"; fi || remote=1
fi
rm -rf /tmp/ke2e-*

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  docker ps -a --format '{{.Names}} {{.Image}}' | while read -r name image; do
    case "$name" in ke2e-*|ke2ed-*) docker rm -f -v "$name" >/dev/null 2>&1 ;; esac
    case "$image" in ke2e-*) docker rm -f -v "$name" >/dev/null 2>&1 ;; esac
  done
  docker images --format '{{.Repository}}:{{.Tag}}' | grep '^ke2e-' | while read -r image; do
    docker rmi -f "$image" >/dev/null 2>&1
  done
fi

if command -v container >/dev/null 2>&1 && container system status >/dev/null 2>&1; then
  container list --all --quiet 2>/dev/null | grep -E '^ke2ed?-' | while read -r name; do
    container stop "$name" >/dev/null 2>&1
    container delete --force "$name" >/dev/null 2>&1
  done
  container image list --quiet 2>/dev/null | grep '^ke2e-' | while read -r image; do
    container image delete "$image" >/dev/null 2>&1
  done
fi

# Tart images the suite baked and the runner clones it made are both named ke2e-*. A real fleet's kinhin-* VMs are
# left alone: the suite's daemon never mints or adopts them, and a Tart lane refuses to start while any exist.
if command -v tart >/dev/null 2>&1; then
  tart list --source local --quiet 2>/dev/null | while read -r name; do
    case "$name" in ke2e-*|ke2ed-*) tart stop "$name" >/dev/null 2>&1; tart delete "$name" >/dev/null 2>&1 ;; esac
  done
fi

echo "e2e-sweep: done ($swept orphaned daemon(s) stopped)"
exit $remote
