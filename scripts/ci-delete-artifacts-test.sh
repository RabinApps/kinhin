#!/bin/bash
# Test for scripts/ci-delete-artifacts.sh, with a stand-in `curl` that answers from files and records every DELETE.
# Runs in scripts/check.sh. No toolchain and no network needed.
set -euo pipefail

cd "$(dirname "$0")/.."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/lists"

# The stand-in: a list request prints lists/<name>.json (or fails when lists/<name>.fail exists); a DELETE appends its
# URL to deleted.txt (or fails when the id is listed in refuse.txt).
cat > "$work/bin/curl" <<'EOF'
#!/bin/bash
url="${*: -1}"
if [[ " $* " == *" -X DELETE "* ]]; then
    id="${url##*/}"
    if grep -qx "$id" "$FAKE/refuse.txt" 2>/dev/null; then exit 22; fi
    echo "$url" >> "$FAKE/deleted.txt"
    exit 0
fi
name="${url##*name=}"
[ ! -e "$FAKE/lists/$name.fail" ] || exit 22
cat "$FAKE/lists/$name.json" 2>/dev/null || echo '{"total_count": 0, "artifacts": []}'
EOF
chmod +x "$work/bin/curl"

artifact() { # artifact <id> <name>: one entry, shaped like the API's
    cat <<EOF
    {"id": $1, "node_id": "x", "name": "$2", "size_in_bytes": 5,
     "url": "https://api.github.com/repos/acme/app/actions/artifacts/$1",
     "archive_download_url": "https://api.github.com/repos/acme/app/actions/artifacts/$1/zip",
     "expired": false, "workflow_run": {"id": 777, "repository_id": 42, "head_sha": "abc"}}
EOF
}

failures=0
fail() {
    echo "FAIL: $*"
    failures=$((failures + 1))
}

run() { # run <arg>...: sets $out and $status, and starts from an empty record of deletions
    : > "$work/deleted.txt"
    status=0
    out=$(PATH="$work/bin:$PATH" FAKE="$work" GH_TOKEN=t GITHUB_REPOSITORY=acme/app GITHUB_RUN_ID=777 \
        GITHUB_API_URL=https://api.github.com bash scripts/ci-delete-artifacts.sh "$@" 2>&1) || status=$?
}

deleted() { sed 's|.*/||' "$work/deleted.txt" | tr '\n' ' ' | sed 's/ $//'; }

# Two attempts of the run uploaded site-build; site-manifest once; nothing else.
{ echo '{"total_count": 2, "artifacts": ['; artifact 11 site-build; echo ','; artifact 12 site-build; echo ']}'; } > "$work/lists/site-build.json"
{ echo '{"total_count": 1, "artifacts": ['; artifact 20 site-manifest; echo ']}'; } > "$work/lists/site-manifest.json"

run site-build site-manifest
[ "$status" = 0 ] || fail "two names: exit $status"
[ "$(deleted)" = "11 12 20" ] || fail "two names: deleted '$(deleted)', want '11 12 20'"
grep -q "/repos/acme/app/actions/artifacts/11$" "$work/deleted.txt" || fail "the DELETE does not go to the artifact's own URL"
[[ $out == *"deleted 3 artifact(s)"* ]] || fail "two names: no count in: $out"

# The run id of `workflow_run` (777) is never taken for an artifact id.
[[ $(deleted) != *777* ]] || fail "deleted the run id"

# A name the run does not have is skipped, and the others still go.
run blob-report-1 site-manifest
[ "$status" = 0 ] || fail "missing name: exit $status"
[ "$(deleted)" = "20" ] || fail "missing name: deleted '$(deleted)', want '20'"
[[ $out == *"blob-report-1: no such artifact"* ]] || fail "missing name: not reported in: $out"

# A failed list or a refused delete warns, goes on, and does not fail the run.
touch "$work/lists/site-build.fail"
run site-build site-manifest
[ "$status" = 0 ] || fail "failed list: exit $status"
[ "$(deleted)" = "20" ] || fail "failed list: deleted '$(deleted)', want '20'"
[[ $out == *"::warning::could not list the artifacts named site-build"* ]] || fail "failed list: no warning in: $out"
rm "$work/lists/site-build.fail"

echo 11 > "$work/refuse.txt"
run site-build
[ "$status" = 0 ] || fail "refused delete: exit $status"
[ "$(deleted)" = "12" ] || fail "refused delete: deleted '$(deleted)', want '12'"
[[ $out == *"::warning::could not delete artifact 11 (site-build)"* ]] || fail "refused delete: no warning in: $out"
rm "$work/refuse.txt"

# A wrong call is the only failure, and it deletes nothing.
run
[ "$status" = 2 ] || fail "no names: exit $status, want 2"
run 'site-build&name=other'
[ "$status" = 2 ] || fail "a name with URL characters: exit $status, want 2"
[ -z "$(deleted)" ] || fail "a name with URL characters: deleted '$(deleted)'"
status=0
PATH="$work/bin:$PATH" FAKE="$work" GITHUB_REPOSITORY=acme/app GITHUB_RUN_ID=777 GH_TOKEN="" \
    bash scripts/ci-delete-artifacts.sh site-build >/dev/null 2>&1 || status=$?
[ "$status" = 2 ] || fail "no token: exit $status, want 2"

if [ "$failures" -gt 0 ]; then
    echo "$failures failure(s)"
    exit 1
fi
echo "ci-delete-artifacts: all cases pass"
