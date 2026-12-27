#!/usr/bin/env bash
# Scripted demo replay for `kinhin eta status`.
#
# Starts the debug-only ETA demo daemon in a throwaway support directory, lets
# it record a scripted batch of finished jobs, and captures `kinhin eta status`
# (text and --json) for the three states a PR screenshot needs:
#
#   00-empty    - store enabled, not built, no samples yet
#   01-building - store built, some samples recorded, below eta.min_samples
#   02-final    - store has eta.min_samples, queue-clear estimate available
#
# Usage:
#   scripts/eta-replay.sh [--bin PATH] [--out DIR] [--tmpdir DIR] [--keep]
#
# PATH must be a debug build: the demo fixture is compiled out of release
# builds. Defaults to .build/debug/kinhin. Output defaults to
# shots/out/eta-replay.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN=""
OUT_DIR="$ROOT/shots/out/eta-replay"
TMP_PARENT=""
KEEP=0
MIN_SAMPLES=20
JOB_MS=10

usage() {
  echo "usage: scripts/eta-replay.sh [--bin PATH] [--out DIR] [--tmpdir DIR] [--keep]" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bin)
      [[ $# -ge 2 ]] || usage
      BIN="$2"
      shift 2
      ;;
    --out)
      [[ $# -ge 2 ]] || usage
      OUT_DIR="$2"
      shift 2
      ;;
    --tmpdir)
      [[ $# -ge 2 ]] || usage
      TMP_PARENT="$2"
      shift 2
      ;;
    --keep)
      KEEP=1
      shift
      ;;
    --help|-h)
      usage
      ;;
    *)
      echo "error: unknown option: $1" >&2
      usage
      ;;
  esac
done

if [[ -z "$BIN" ]]; then
  if [[ -x "$ROOT/.build/debug/kinhin" ]]; then
    BIN="$ROOT/.build/debug/kinhin"
  elif [[ -x "$ROOT/.build/release/kinhin" ]]; then
    echo "error: only a release build was found at $ROOT/.build/release/kinhin" >&2
    echo "       the ETA demo fixture is debug-only; build the debug CLI:" >&2
    echo "       swift build --build-system swiftbuild --product kinhin" >&2
    exit 2
  else
    echo "error: cannot find a built kinhin CLI at $ROOT/.build/debug/kinhin" >&2
    echo "       build it first: swift build --build-system swiftbuild --product kinhin" >&2
    exit 2
  fi
fi
if [[ ! -x "$BIN" ]]; then
  echo "error: --bin is not an executable: $BIN" >&2
  exit 2
fi

if [[ -n "$TMP_PARENT" ]]; then
  mkdir -p "$TMP_PARENT"
  WORK_DIR="$(mktemp -d "$TMP_PARENT/kinhin-eta-replay.XXXXXX")"
else
  WORK_DIR="$(mktemp -d /tmp/kinhin-eta-replay.XXXXXX)"
fi
SUPPORT_DIR="$WORK_DIR/support"
SOCKET_PATH="$SUPPORT_DIR/daemon.sock"
if (( ${#SOCKET_PATH} >= 100 )); then
  rm -rf "$WORK_DIR"
  echo "error: the temp support path is too long for a unix socket (${#SOCKET_PATH} chars)" >&2
  echo "       pass --tmpdir /tmp" >&2
  exit 2
fi
mkdir -p "$SUPPORT_DIR" "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

cat > "$SUPPORT_DIR/config.yaml" <<YAML
eta:
  enabled: true
  lookback_days: 30
  max_samples: 2000
  min_samples: ${MIN_SAMPLES}
# A Linux host refuses a config without one; the demo starts no job.
docker:
  image: demo
YAML

export KINHIN_SUPPORT_DIR="$SUPPORT_DIR"
export KINHIN_TOKEN_STORE=env

DAEMON_LOG="$WORK_DIR/daemon.log"
DAEMON_PID=""

cleanup() {
  status=$?
  trap - EXIT
  if [[ -n "$DAEMON_PID" ]] && kill -0 "$DAEMON_PID" 2>/dev/null; then
    kill "$DAEMON_PID" 2>/dev/null || true
    for ((i = 0; i < 20; i++)); do
      if ! kill -0 "$DAEMON_PID" 2>/dev/null; then break; fi
      sleep 0.05
    done
    if kill -0 "$DAEMON_PID" 2>/dev/null; then kill -9 "$DAEMON_PID" 2>/dev/null || true; fi
    wait "$DAEMON_PID" 2>/dev/null || true
  fi
  if (( status != 0 )); then
    echo "eta replay failed (exit $status)" >&2
    for log in "$DAEMON_LOG" "$SUPPORT_DIR/logs/kinhin.log"; do
      if [[ -s "$log" ]]; then
        echo "--- $log ---" >&2
        tail -n 40 "$log" >&2
      fi
    done
  fi
  if (( KEEP == 0 )) && [[ -n "${WORK_DIR:-}" ]]; then
    rm -rf "$WORK_DIR"
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The demo records its first job once $GATE/record exists and the rest once $GATE/finish does, so each state holds
# until it is captured, however slow the machine is.
GATE="$WORK_DIR/gate"
mkdir -p "$GATE"
KINHIN_ETA_DEMO=1 KINHIN_ETA_DEMO_GATE="$GATE" KINHIN_ETA_DEMO_START_DELAY_MS=0 KINHIN_ETA_DEMO_JOB_MS="$JOB_MS" \
  "$BIN" daemon >"$DAEMON_LOG" 2>&1 &
DAEMON_PID=$!

capture_state() {
  local name="$1"
  "$BIN" eta status --json > "$OUT_DIR/$name.json"
  "$BIN" eta status > "$OUT_DIR/$name.txt"
}

ready=0
for ((i = 0; i < 200; i++)); do
  if ! kill -0 "$DAEMON_PID" 2>/dev/null; then
    echo "error: demo daemon exited before it answered" >&2
    exit 1
  fi
  if "$BIN" eta status --json >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 0.05
done
if (( ready == 0 )); then
  echo "error: demo daemon did not answer within 10 seconds" >&2
  exit 1
fi

# State 1: fresh store, before the first scripted job finishes.
capture_state "00-empty"
touch "$GATE/record"

# State 2: the store has started recording finished jobs, but is still below min_samples.
probe="$WORK_DIR/probe-building.json"
building_ok=0
for ((i = 0; i < 400; i++)); do
  if "$BIN" eta status --json > "$probe" 2>/dev/null &&
    grep -Eq '"storeBuilt"[[:space:]]*:[[:space:]]*true' "$probe" &&
    ! grep -q '"queueClear"' "$probe"; then
    building_ok=1
    break
  fi
  sleep 0.05
done
if (( building_ok == 0 )); then
  echo "error: never observed the store in the building state" >&2
  exit 1
fi
capture_state "01-building"
touch "$GATE/finish"

# State 3: at least min_samples recorded, so queueClear and the estimate appear.
probe="$WORK_DIR/probe-final.json"
final_ok=0
for ((i = 0; i < 400; i++)); do
  if "$BIN" eta status --json > "$probe" 2>/dev/null &&
    grep -q '"queueClear"' "$probe" &&
    grep -Eq '"estimatedClearSeconds"[[:space:]]*:[[:space:]]*[0-9]' "$probe"; then
    final_ok=1
    break
  fi
  sleep 0.05
done
if (( final_ok == 0 )); then
  echo "error: never observed the final ETA payload with an estimate" >&2
  exit 1
fi
capture_state "02-final"

for name in 00-empty 01-building 02-final; do
  if [[ ! -s "$OUT_DIR/$name.json" || ! -s "$OUT_DIR/$name.txt" ]]; then
    echo "error: missing output for $name in $OUT_DIR" >&2
    exit 1
  fi
done

# The Swift image has no Python. EtaReplayScriptTests checks the same payloads by itself.
if ! command -v python3 >/dev/null; then
  echo "note: python3 not found; the captured payloads were not checked" >&2
else
python3 - "$OUT_DIR" "$SUPPORT_DIR" "$MIN_SAMPLES" <<'PY'
import json
import os
import re
import sqlite3
import sys

out, support, min_samples = sys.argv[1], sys.argv[2], int(sys.argv[3])


def load_json(name):
    with open(os.path.join(out, name + ".json"), "r", encoding="utf-8") as f:
        return json.load(f)


def load_text(name):
    with open(os.path.join(out, name + ".txt"), "r", encoding="utf-8") as f:
        return f.read()


empty = load_json("00-empty")
building = load_json("01-building")
final = load_json("02-final")
empty_text = load_text("00-empty")
building_text = load_text("01-building")
final_text = load_text("02-final")

errors = []


def check(ok, message):
    if not ok:
        errors.append(message)


check(empty.get("enabled") is True, "00-empty: enabled must be true")
check(empty.get("storeBuilt") is False, "00-empty: storeBuilt must be false")
check(empty.get("queueClear") is None, "00-empty: queueClear must be absent")
check(empty.get("samples") == 0, "00-empty: samples must be 0")
check(empty.get("minSamples") == min_samples, "00-empty: minSamples must equal min_samples")
check(empty.get("lookbackDays") == 30, "00-empty: lookbackDays must be 30")
check("store not built" in empty_text, "00-empty txt: expected 'store not built'")
check("0 of %d finished jobs recorded" % min_samples in empty_text,
      "00-empty txt: expected the sample progress line")

check(building.get("enabled") is True, "01-building: enabled must be true")
check(building.get("storeBuilt") is True, "01-building: storeBuilt must be true")
check(building.get("queueClear") is None, "01-building: queueClear must be absent below min_samples")
building_samples = building.get("samples")
check(isinstance(building_samples, int) and 0 < building_samples < min_samples,
      "01-building: samples must be between 1 and min_samples - 1")
check(building.get("minSamples") == min_samples, "01-building: minSamples must equal min_samples")
check(building.get("lookbackDays") == 30, "01-building: lookbackDays must be 30")
check("store built" in building_text and "not enough samples" in building_text,
      "01-building txt: expected the store-built, not-enough-samples line")
check(re.search(r"\b[1-9][0-9]* of %d finished jobs recorded" % min_samples, building_text) is not None,
      "01-building txt: expected the sample progress line")

qc = final.get("queueClear")
check(final.get("enabled") is True, "02-final: enabled must be true")
check(final.get("storeBuilt") is True, "02-final: storeBuilt must be true")
check(isinstance(final.get("samples"), int) and final["samples"] >= min_samples,
      "02-final: samples must be >= min_samples")
check(final.get("minSamples") == min_samples, "02-final: minSamples must equal min_samples")
check(final.get("lookbackDays") == 30, "02-final: lookbackDays must be 30")
check(isinstance(qc, dict), "02-final: queueClear must be present")
if isinstance(qc, dict):
    check(qc.get("samples", 0) >= min_samples, "02-final: samples must be >= min_samples")
    check(qc.get("queueDepth", 0) > 0, "02-final: queueDepth must be > 0")
    check(qc.get("effectiveJobCapacity", 0) > 0, "02-final: effectiveJobCapacity must be > 0")
    check(qc.get("typicalDurationSeconds") is not None, "02-final: typicalDurationSeconds must be present")
    check(qc.get("medianDurationSeconds") is not None, "02-final: medianDurationSeconds must be present")
    check(qc.get("estimatedClearSeconds") is not None, "02-final: estimatedClearSeconds must be present")
check("s to clear" in final_text, "02-final txt: expected the estimate line")

db = os.path.join(support, "eta.sqlite")
if os.path.exists(db):
    try:
        con = sqlite3.connect(db)
        try:
            count = con.execute("select count(*) from job_timings").fetchone()[0]
        finally:
            con.close()
        check(count >= min_samples, "store: expected at least %d rows, got %d" % (min_samples, count))
    except sqlite3.Error as err:
        errors.append("store: could not read eta.sqlite: %s" % err)

if errors:
    print("error: captured ETA states did not match the expected payloads:", file=sys.stderr)
    for err in errors:
        print("  - " + err, file=sys.stderr)
    sys.exit(1)


def summary(payload):
    q = payload.get("queueClear")
    if q:
        return "samples=%d queueDepth=%d capacity=%d estimatedClearSeconds=%.1f" % (
            q["samples"], q["queueDepth"], q["effectiveJobCapacity"], q["estimatedClearSeconds"])
    return "storeBuilt=%s samples=%s/%s queueClear=absent" % (
        str(payload.get("storeBuilt")).lower(), payload.get("samples"), payload.get("minSamples"))


print("00-empty:    " + summary(empty))
print("01-building: " + summary(building))
print("02-final:    " + summary(final))
PY
fi

for name in 00-empty 01-building 02-final; do
  echo "wrote $OUT_DIR/$name.json"
  echo "wrote $OUT_DIR/$name.txt"
done
echo "eta replay done"
