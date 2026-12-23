#!/bin/bash
# Publishes a release's notes as an entry of kinhin's SupDesk changelog (https://docs.supdesk.app/en/api/changelog).
#
#   SUPDESK_API_KEY=sd_live_... scripts/supdesk-changelog.sh <version> <notes-file>
#
# release.yml runs it after the GitHub Release exists. Run it by hand after a local publish (`gh release create`),
# which the workflow skips. The entry is published, which emails SupDesk's changelog subscribers once. A repeat for the
# same version sends the same Idempotency-Key, so it returns the first answer instead of a second entry.
# Without SUPDESK_API_KEY it does nothing and succeeds, so the release workflow works before the key is set.
# SUPDESK_API_URL overrides https://api.supdesk.app/v1 (used by the tests).
set -euo pipefail

[ $# -eq 2 ] || { echo "usage: scripts/supdesk-changelog.sh <version> <notes-file>" >&2; exit 2; }
VERSION="$1"
NOTES="$2"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta-[0-9]+)?$ ]] || { echo "FATAL: '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]" >&2; exit 1; }
[ -s "$NOTES" ] || { echo "FATAL: notes file '$NOTES' is missing or empty" >&2; exit 1; }

if [ -z "${SUPDESK_API_KEY:-}" ]; then
    echo "::notice::SUPDESK_API_KEY is not set; not posting v$VERSION to SupDesk"
    exit 0
fi

# CHANGELOG groups (bold lines) become SupDesk labels; one that matches none gets "Improved".
labels="$(awk '
    /^\*\*Added\*\*$/    { l["New"] = 1 }
    /^\*\*Changed\*\*$/  { l["Improved"] = 1 }
    /^\*\*Fixed\*\*$/    { l["Fixed"] = 1 }
    /^\*\*Removed\*\*$/  { l["Removed"] = 1 }
    /^\*\*Security\*\*$/ { l["Security"] = 1 }
    END { for (k in l) print k }
' "$NOTES" | sort)"
[ -n "$labels" ] || labels="Improved"

payload="$(jq -n --arg title "v$VERSION" --arg version "$VERSION" --rawfile body "$NOTES" --arg labels "$labels" \
    '{title: $title, body: $body, version: $version, status: "published", locale: "en",
      labels: ($labels | split("\n") | map(select(length > 0)))}')"

response="$(mktemp)"
trap 'rm -f "$response"' EXIT
status="$(curl -sS --retry 3 -o "$response" -w '%{http_code}' -X POST "${SUPDESK_API_URL:-https://api.supdesk.app/v1}/changelog" \
    -H "Authorization: Bearer $SUPDESK_API_KEY" -H "Content-Type: application/json" \
    -H "Idempotency-Key: kinhin-changelog-v$VERSION" --data "$payload")"
case "$status" in
    200 | 201) echo "supdesk: published v$VERSION ($(jq -r '.data.id // "?"' "$response"))" ;;
    *)
        # SupDesk's error body is {"error":{"code","message"}}; it never echoes the key.
        echo "::error::SupDesk answered HTTP $status: $(jq -r '.error.message // empty' "$response" 2>/dev/null || true)" >&2
        exit 1
        ;;
esac
