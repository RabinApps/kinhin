#!/bin/bash
# Tests scripts/release-notes.sh and scripts/supdesk-changelog.sh with stub `gh` and `curl`. No network, no toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
failures=0
fail() { echo "FAIL: $*"; failures=$((failures + 1)); }

cat > "$tmp/CHANGELOG.md" <<'C'
# Changelog

## Unreleased

## v1.2.3

**Added**

- A thing

**Fixed**

- Another

## v1.2.2

- Old
C

# gh: prints $GH_BODY, or fails when GH_FAIL is set.
cat > "$tmp/bin/gh" <<'S'
#!/bin/bash
[ -z "${GH_FAIL:-}" ] || exit 1
printf '%s\n' "$GH_BODY"
S
# curl: records the request body, answers with $CURL_STATUS.
cat > "$tmp/bin/curl" <<'S'
#!/bin/bash
out=""; data=""; while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift ;; --data) data="$2"; shift ;; -H) echo "$2" >> "$CURL_LOG"; shift ;; esac; shift; done
printf '%s' "$data" > "$CURL_DATA"
echo '{"data":{"id":"ch_1"},"error":{"message":"nope"}}' > "$out"
printf '%s' "${CURL_STATUS:-201}"
S
chmod +x "$tmp/bin/gh" "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH" CHANGELOG="$tmp/CHANGELOG.md" GITHUB_REPOSITORY=o/r GH_TOKEN=x GITHUB_SHA=abc
export GH_BODY="## What's Changed
* PR one" CURL_LOG="$tmp/curl.log" CURL_DATA="$tmp/curl.data"

notes() { bash scripts/release-notes.sh "$@" 2>/dev/null; }

out="$(notes 1.2.3)"
grep -q '^- A thing' <<<"$out" || fail "section missing"
grep -q "^### What's changed" <<<"$out" || fail "generated heading missing"
grep -q 'PR one' <<<"$out" || fail "generated list missing"
grep -q 'Old' <<<"$out" && fail "another version's section leaked"

out="$(GH_FAIL=1 notes 1.2.3)"
grep -q '^- A thing' <<<"$out" && ! grep -q 'PR one' <<<"$out" || fail "API failure should leave the section alone"

out="$(notes 9.9.9)"
grep -q 'PR one' <<<"$out" && ! grep -q "What's changed" <<<"$out" || fail "missing section should give the generated list alone"

GH_FAIL=1 bash scripts/release-notes.sh 9.9.9 >/dev/null 2>&1 && fail "no notes at all must fail"
bash scripts/release-notes.sh 1.2 >/dev/null 2>&1 && fail "bad version must fail"

printf '**Added**\n\n- x\n\n**Fixed**\n\n- y\n' > "$tmp/notes.md"
SUPDESK_API_KEY= bash scripts/supdesk-changelog.sh 1.2.3 "$tmp/notes.md" >/dev/null || fail "no key must succeed"
[ ! -e "$tmp/curl.data" ] || fail "no key must not call the API"

SUPDESK_API_KEY=k bash scripts/supdesk-changelog.sh 1.2.3 "$tmp/notes.md" >/dev/null || fail "post failed"
[ "$(jq -r '.title' "$tmp/curl.data")" = v1.2.3 ] || fail "title"
[ "$(jq -r '.status' "$tmp/curl.data")" = published ] || fail "status"
[ "$(jq -c '.labels' "$tmp/curl.data")" = '["Fixed","New"]' ] || fail "labels: $(jq -c .labels "$tmp/curl.data")"
grep -q 'Idempotency-Key: kinhin-changelog-v1.2.3' "$tmp/curl.log" || fail "idempotency key"
CURL_STATUS=401 SUPDESK_API_KEY=k bash scripts/supdesk-changelog.sh 1.2.3 "$tmp/notes.md" >/dev/null 2>&1 && fail "HTTP 401 must fail"

[ "$failures" -eq 0 ] || { echo "$failures failure(s)"; exit 1; }
echo "release-notes: ok"
