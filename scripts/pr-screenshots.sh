#!/bin/bash
# Host screenshots for a pull request's description: copies the images to pr-<number>/ on the `pr-assets` branch, pushes
# it, and prints a Markdown image line per file to paste into the PR body. `gh` cannot upload images, and committing them
# to the PR's own branch would ship them with the change. See "Pull requests" in CONTRIBUTING.md.
#   scripts/pr-screenshots.sh <pr-number> <image>...
set -euo pipefail

if [ $# -lt 2 ] || ! [[ "$1" =~ ^[0-9]+$ ]]; then
    echo "usage: $0 <pr-number> <image>..." >&2
    exit 2
fi
pr="$1"
shift
for f in "$@"; do
    [ -f "$f" ] || {
        echo "no such file: $f" >&2
        exit 1
    }
done

root="$(git rev-parse --show-toplevel)"
repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
tmp="$(mktemp -d)"
trap 'git -C "$root" worktree remove --force "$tmp" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT

git -C "$root" fetch -q origin pr-assets
git -C "$root" worktree add -q --detach "$tmp" origin/pr-assets
mkdir -p "$tmp/pr-$pr"
for f in "$@"; do cp "$f" "$tmp/pr-$pr/"; done
git -C "$tmp" add "pr-$pr"
if git -C "$tmp" diff --cached --quiet; then
    echo "pr-assets already has these images" >&2
else
    git -C "$tmp" commit -q -m "Screenshots for PR $pr"
    git -C "$tmp" push -q origin HEAD:refs/heads/pr-assets
fi

for f in "$@"; do
    name="$(basename "$f")"
    echo "![${name%.*}](https://raw.githubusercontent.com/$repo/pr-assets/pr-$pr/$name)"
done
