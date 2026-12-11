#!/bin/bash
# Shared by scripts/build-app.sh and scripts/dev-run.sh, like bundle-version.sh.
# Sourced, not executed.

LOCAL_SIGNING_NAME="Kinhin Local Signing"

# Prints the SHA-1 hash of the local signing identity, or nothing.
local_signing_id() {
    security find-identity -v -p codesigning 2>/dev/null |
        awk -v want="$LOCAL_SIGNING_NAME" -F'"' '$2 == want { sub(/^.*\) /, "", $1); gsub(/[ \t]/, "", $1); print $1; exit }'
}
