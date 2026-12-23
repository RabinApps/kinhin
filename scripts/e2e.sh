#!/bin/bash
# Run the end-to-end suite (Tests/E2E): real forges in containers, real runners, real guests.
#
# This is NOT part of scripts/check.sh or CI's per-PR job: it boots containers/VMs and needs Docker, so it runs on
# a dedicated Mac (see .github/workflows/e2e.yml and docs/e2e-testing.md).
#
#   scripts/e2e.sh                 quick tier: CLI, security and coverage guards (no Docker needed)
#   scripts/e2e.sh --local         + Gitea/Forgejo lifecycle, fleet behavior, smoke toolchains (Docker/container)
#   scripts/e2e.sh --full          + GitLab CE, the Tart macOS/Linux, Linux host VM and host lanes, the whole toolchain
#                                  catalog (hours, GBs)
#   scripts/e2e.sh --local -- --filter LifecycleTests     extra args after -- go to `swift test`
#
# Narrow the matrix with KINHIN_E2E_FORGES=gitea,forgejo and KINHIN_E2E_RUNTIMES=docker,appleContainer.
# Other switches: KINHIN_E2E_KEEP=1 (keep sandboxes), KINHIN_E2E_TART_BASE=<macOS tart image> (Tart macOS lane),
# KINHIN_E2E_TART_LINUX_BASE=<Linux tart image> (Tart Linux lane), KINHIN_E2E_HOST=1 (host lane),
# KINHIN_E2E_LINUX_HOST_VM=<VM from scripts/e2e-linux-host-setup.sh provision> (kinhin on a Linux host, in that VM),
# KINHIN_E2E_GITHUB_TOKEN + KINHIN_E2E_GITHUB_REPO (the gated GitHub lane),
# KINHIN_E2E_BUILDKITE_TOKEN + KINHIN_E2E_BUILDKITE_SCOPE (the gated Buildkite lane),
# KINHIN_E2E_BITBUCKET_TOKEN + KINHIN_E2E_BITBUCKET_SCOPE (the gated Bitbucket lane),
# KINHIN_E2E_AZURE_TOKEN + _ORG + _PROJECT + _POOL (the gated Azure DevOps lane).
set -euo pipefail

cd "$(dirname "$0")/.."
root="$PWD"

tier=quick
extra=()
while [ $# -gt 0 ]; do
  case "$1" in
    --quick) tier=quick ;;
    --local) tier=local ;;
    --full) tier=full ;;
    --) shift; extra=("$@"); break ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

# The suite boots containers and VMs on the machine it runs on, so it runs in CI (GITHUB_ACTIONS is set there). A local
# run is the exception: only when the user asks for that specific test, and then with KINHIN_E2E_LOCAL=1 set.
if [ -z "${GITHUB_ACTIONS:-}" ] && [ "${KINHIN_E2E_LOCAL:-}" != "1" ]; then
  echo "scripts/e2e.sh runs in CI (the e2e.yml workflow). For a local run the user asked for, set KINHIN_E2E_LOCAL=1." >&2
  exit 1
fi

# A forge asked for by name without its settings would skip every test and still look like a pass.
require() {
  local forge="$1" name missing=""
  shift
  case ",${KINHIN_E2E_FORGES:-}," in *",$forge,"*) ;; *) return 0 ;; esac
  for name in "$@"; do
    [ -n "${!name:-}" ] || missing="$missing $name"
  done
  [ -z "$missing" ] && return 0
  echo "KINHIN_E2E_FORGES names $forge, but these are not set (or not exported) in this shell:$missing" >&2
  exit 2
}
require github KINHIN_E2E_GITHUB_TOKEN KINHIN_E2E_GITHUB_REPO
require buildkite KINHIN_E2E_BUILDKITE_TOKEN KINHIN_E2E_BUILDKITE_SCOPE
require bitbucket KINHIN_E2E_BITBUCKET_TOKEN KINHIN_E2E_BITBUCKET_SCOPE
require azuredevops KINHIN_E2E_AZURE_TOKEN KINHIN_E2E_AZURE_ORG KINHIN_E2E_AZURE_PROJECT KINHIN_E2E_AZURE_POOL

# The suite needs a DEBUG kinhin: only debug builds read forge tokens from the environment
# (KINHIN_TOKEN_STORE=env), which keeps the run off the developer's Keychain.
echo "==> building kinhin (debug)"
swift build --product kinhin

# Built now, so that cleaning up after a Ctrl-C never waits for a build.
swift build --package-path Tests/E2E --product e2e-cleanup

# An earlier run that was killed leaves daemons, containers, sandboxes and things on a hosted forge behind; clear them
# first and again on exit. A failing sweep never changes the exit status.
"$root/scripts/e2e-sweep.sh" || true
clean_up() {
  # A second Ctrl-C must not stop this halfway. e2e-cleanup allows one again when only waiting is left.
  trap '' INT TERM HUP
  set +e
  echo "==> cleaning up (please wait)"
  # Absolute path: the script cd's into Tests/E2E later.
  "$root/scripts/e2e-sweep.sh" --force
}
trap clean_up EXIT

export KINHIN_E2E=1
export KINHIN_E2E_BIN="$PWD/.build/debug/kinhin"

case "$tier" in
  quick) filter=(--filter 'CLITests|SecurityTests|CoverageTests|TartGuardTests|LinuxHostLaneTests|TelemetryTests') ;;
  local) filter=() ;;
  full)
    filter=()
    export KINHIN_E2E_HEAVY=1
    export KINHIN_E2E_TOOLCHAINS=full
    # Every runtime: the curated Tart bases (tens of GB once) and the host lane, unless the caller chose otherwise.
    if command -v tart >/dev/null 2>&1; then
      export KINHIN_E2E_TART_BASE="${KINHIN_E2E_TART_BASE:-ghcr.io/cirruslabs/macos-tahoe-base:latest}"
      export KINHIN_E2E_TART_LINUX_BASE="${KINHIN_E2E_TART_LINUX_BASE:-ghcr.io/cirruslabs/ubuntu:latest}"
    fi
    export KINHIN_E2E_HOST="${KINHIN_E2E_HOST:-1}"
    # The Linux host lane, when its base VM was provisioned (scripts/e2e-linux-host-setup.sh provision).
    if command -v tart >/dev/null 2>&1 && tart list --source local --quiet 2>/dev/null | grep -qx linux-host-e2e; then
      export KINHIN_E2E_LINUX_HOST_VM="${KINHIN_E2E_LINUX_HOST_VM:-linux-host-e2e}"
    fi
    ;;
esac

# The Linux host lane runs a debug Linux kinhin of this checkout inside its VM, built in Docker on this Mac.
if [ -n "${KINHIN_E2E_LINUX_HOST_VM:-}" ] && [ -z "${KINHIN_E2E_LINUX_HOST_BIN:-}" ]; then
  echo "==> building kinhin (debug) for the Linux host lane"
  "$root/scripts/e2e-linux-host-setup.sh" build
fi

echo "==> running the $tier tier"
cd Tests/E2E
# Not `exec`: the EXIT trap above must run to sweep leftovers, also when the tests fail or are interrupted.
status=0
if [ ${#extra[@]} -gt 0 ]; then
  swift test ${filter[@]+"${filter[@]}"} "${extra[@]}" || status=$?
else
  swift test ${filter[@]+"${filter[@]}"} || status=$?
fi
exit $status
