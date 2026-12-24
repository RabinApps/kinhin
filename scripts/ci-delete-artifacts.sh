#!/bin/bash
# Deletes artifacts of the current workflow run by exact name, for artifacts that only carry files from one job to
# another: once the jobs that download them are done, nothing reads them again, and without this they stay until their
# retention ends.
#
#   scripts/ci-delete-artifacts.sh NAME...
#
# Reads GH_TOKEN (a token with `actions: write`), GITHUB_REPOSITORY and GITHUB_RUN_ID; GITHUB_API_URL when set.
# A name the run does not have is skipped. Every copy of a name goes, including those of earlier attempts of the run.
#
# Best effort: a failed request prints a warning and the script still exits 0, because `retention-days` on the upload
# removes the artifact later anyway and a clean-up must not fail a run. Only a wrong call exits 2.
#
# Needs curl and grep only, which every runner has. Tested by scripts/ci-delete-artifacts-test.sh.
set -uo pipefail

[ "$#" -gt 0 ] || { echo "usage: $0 NAME..." >&2; exit 2; }
for var in GH_TOKEN GITHUB_REPOSITORY GITHUB_RUN_ID; do
    [ -n "${!var:-}" ] || { echo "$0: $var is not set" >&2; exit 2; }
done

api="${GITHUB_API_URL:-https://api.github.com}/repos/$GITHUB_REPOSITORY/actions"
headers=(-H "Authorization: Bearer $GH_TOKEN" -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: 2022-11-28")

deleted=0
for name in "$@"; do
    [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || { echo "$0: not an artifact name: '$name'" >&2; exit 2; }
    if ! list=$(curl -fsS --retry 3 "${headers[@]}" "$api/runs/$GITHUB_RUN_ID/artifacts?per_page=100&name=$name"); then
        echo "::warning::could not list the artifacts named $name; they stay until their retention ends"
        continue
    fi
    # An artifact's own `url` ends in its id. Its `archive_download_url` goes on with /zip, so it does not match.
    ids=$(grep -oE '/actions/artifacts/[0-9]+"' <<<"$list" | grep -oE '[0-9]+' | sort -un)
    [ -n "$ids" ] || { echo "$name: no such artifact in this run"; continue; }
    for id in $ids; do
        if curl -fsS --retry 3 -X DELETE -o /dev/null "${headers[@]}" "$api/artifacts/$id"; then
            echo "$name: deleted artifact $id"
            deleted=$((deleted + 1))
        else
            echo "::warning::could not delete artifact $id ($name); it stays until its retention ends"
        fi
    done
done
echo "deleted $deleted artifact(s)"
