#!/usr/bin/env bash
# Smoke test of the built Worker: serves .open-next locally with wrangler and checks what the live site must do.
#   scripts/smoke.sh      (after scripts/build-site.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
command -v pgrep >/dev/null || { echo "smoke: pgrep not found (install procps)" >&2; exit 1; }
port=${PORT:-8788}
base=http://localhost:$port

# Outside CI, reuse a server that is already answering on the port (a developer's `wrangler dev`); otherwise start one and stop
# it, and everything it spawned, when this script ends. In CI never reuse one: runners can share a host's ports, so it may be
# another job's build.
started=0
log="${TMPDIR:-/tmp}/kinhin-wrangler-$port.log"
if curl -s -o /dev/null "$base/" 2>/dev/null; then
  if [ -n "${CI:-}" ]; then
    echo "smoke: something is already listening on $base; set PORT to a free port" >&2
    exit 1
  fi
  echo "smoke: using the server already running at $base"
else
  npx opennextjs-cloudflare populateCache local >/dev/null
  npx wrangler dev --local --port "$port" >"$log" 2>&1 &
  pid=$!
  started=1
fi

# `kill $pid` alone only stops the npx wrapper: wrangler and the workerd that listens on the port are its descendants, and would
# stay behind holding the port for the next step.
killtree() {
  local child
  for child in $(pgrep -P "$1" 2>/dev/null); do killtree "$child"; done
  kill "$1" 2>/dev/null || true
}
cleanup() {
  [ "$started" = 1 ] || return 0
  killtree "$pid"
  for _ in $(seq 1 20); do curl -fsS -o /dev/null "$base/" 2>/dev/null || return 0; sleep 0.5; done
  # Something is still listening (a detached workerd): stop whatever holds the port.
  if command -v lsof >/dev/null 2>&1; then lsof -ti "tcp:$port" 2>/dev/null | xargs kill 2>/dev/null || true; fi
}
trap cleanup EXIT
# A server we started counts only once its own log says it is ready on this port: an answer alone could come from another
# process that took the port first, while ours is still starting.
ready() {
  [ "$started" = 0 ] || { kill -0 "$pid" 2>/dev/null && grep -qE "Ready on http://localhost:$port([^0-9]|\$)" "$log"; } || return 1
  curl -fsS -o /dev/null "$base/" 2>/dev/null
}
for _ in $(seq 1 60); do
  ready && break
  [ "$started" = 1 ] && ! kill -0 "$pid" 2>/dev/null && break
  sleep 1
done
if ! ready; then
  echo "smoke: the server did not start on $base" >&2
  if [ "$started" = 1 ]; then cat "$log" >&2; fi
  exit 1
fi

fail=0
check() { # <description> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; fail=1; fi
}
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
header() { curl -s -D - -o /dev/null "${@:2}" | tr -d '\r' | grep -i "^$1:" | head -n 1 | cut -d: -f2- | sed 's/^ *//' | cut -d';' -f1; }

check "home is HTML" 200 "$(code "$base/")"
check "a docs page is HTML" 200 "$(code "$base/guide/quick-start")"
check ".md copy of a page" "text/markdown" "$(header content-type "$base/guide/quick-start.md")"
check ".md copy of the home page" 200 "$(code "$base/index.md")"
check "Accept: text/markdown returns markdown" "text/markdown" "$(header content-type -H 'Accept: text/markdown' "$base/guide/quick-start")"
check "browsers still get HTML" "text/html" "$(header content-type -H 'Accept: text/html,*/*;q=0.8' "$base/guide/quick-start")"
check "markdown starts with the title" "# Quick start" "$(curl -s -H 'Accept: text/markdown' "$base/guide/quick-start" | head -n 1)"
check "llms.txt" 200 "$(code "$base/llms.txt")"
check "llms-full.txt" 200 "$(code "$base/llms-full.txt")"
check "search index" 200 "$(code "$base/search-index.json")"
check "sitemap" 200 "$(code "$base/sitemap.xml")"
check "old .html URL redirects" 308 "$(code "$base/how-many-macos-vms-can-run-at-once.html")"
check "unknown page is a 404" 404 "$(code "$base/definitely-not-a-page")"
# Old release snapshots, when this build has any.
for tag in $(node -e 'for (const v of JSON.parse(require("fs").readFileSync("versions.json","utf8"))) console.log(v)'); do
  [ -d "public/$tag" ] && check "snapshot $tag" 200 "$(code "$base/$tag/guide/quick-start")"
done
[ -f public/appcast.xml ] && check "Sparkle appcast" 200 "$(code "$base/appcast.xml")"
if [ "$fail" != 0 ] && [ "$started" = 1 ]; then
  echo "smoke: server log:" >&2
  tail -n 50 "$log" >&2
fi
exit $fail
