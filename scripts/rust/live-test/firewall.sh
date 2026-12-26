#!/bin/bash
# Builds kinhin's firewall image with the certificates of KINHIN_LIVE_CA, for a network whose proxy opens TLS connections.
# Without the variable it does nothing, and kinhin builds the image itself. Run it from the root of the repository.
set -euo pipefail

[[ -n "${KINHIN_LIVE_CA:-}" ]] || exit 0
folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT

# The same sources and tag as in crates/kinhin-runtimes/src/firewall/image.rs, which then has nothing to build.
cp firewall/Dockerfile firewall/go.mod firewall/go.sum firewall/main.go "$folder"
cp "$KINHIN_LIVE_CA" "$folder/ca.crt"
tag="$(cd firewall && {
    for file in Dockerfile go.mod go.sum; do printf '%s\0' "$file"; cat "$file"; printf '\0'; done
    printf 'main.go\0'; cat main.go
} | openssl dgst -sha256 -r | cut -c1-16)"
awk '{ print } /^WORKDIR / { print "COPY ca.crt /etc/ssl/certs/ca-certificates.crt" }' firewall/Dockerfile |
    docker build --quiet --file - --target helper --tag "kinhin-firewall:$tag" "$folder" >/dev/null
