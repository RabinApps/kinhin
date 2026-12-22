#!/bin/bash
# The notes of a release, on stdout: the version's CHANGELOG.md section, then GitHub's generated "What's changed" list.
# The GitHub Release body and the SupDesk changelog entry are both this text, in CI and in a local publish.
#
#   scripts/release-notes.sh <version>        e.g. 0.0.1-beta-11
#
# Needs `gh` and GH_TOKEN for the generated list; without them (or if the call fails) the CHANGELOG section stands alone.
# A version with no CHANGELOG section gets the generated list alone, with a warning. Fails only when both are empty.
# CHANGELOG=<path> points it at another file (used by the tests). GITHUB_REPOSITORY picks the repository.
set -euo pipefail
cd "$(dirname "$0")/.."

[ $# -eq 1 ] || { echo "usage: scripts/release-notes.sh <version>" >&2; exit 2; }
VERSION="$1"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta-[0-9]+)?$ ]] || { echo "FATAL: '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]" >&2; exit 1; }
FILE="${CHANGELOG:-CHANGELOG.md}"

section="$(awk -v h="## v$VERSION" '$0 == h {f=1; next} /^## /{f=0} f' "$FILE")"
# Trim blank lines at both ends.
section="$(printf '%s\n' "$section" | sed -e '/./,$!d' | sed -e ':a' -e '/^\n*$/{$d;N;ba' -e '}')"

generated=""
if command -v gh >/dev/null 2>&1 && [ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ]; then
    repo="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null || true)}"
    if [ -n "$repo" ]; then
        # No previous_tag_name: GitHub picks the previous release itself, which works in a shallow CI checkout too.
        generated="$(gh api -X POST "repos/$repo/releases/generate-notes" \
            -f tag_name="v$VERSION" -f target_commitish="${GITHUB_SHA:-$(git rev-parse HEAD)}" --jq .body 2>/dev/null || true)"
    fi
fi
[ -n "$generated" ] || echo "release-notes: no generated notes (no gh, token or answer); using the CHANGELOG section alone" >&2
[ -n "$section" ] || echo "::warning::CHANGELOG.md has no '## v$VERSION' section; the notes are GitHub's generated list" >&2

[ -n "$section$generated" ] || { echo "FATAL: no notes for v$VERSION: no CHANGELOG section and nothing generated" >&2; exit 1; }
[ -z "$section" ] || printf '%s\n' "$section"
if [ -n "$generated" ]; then
    [ -z "$section" ] || printf '\n'
    # Under a heading, when a CHANGELOG section came first, so the two parts do not run together.
    [ -z "$section" ] || printf '### What'"'"'s changed\n\n'
    printf '%s\n' "$generated"
fi
