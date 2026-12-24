#!/bin/bash
# Prints an address of this machine that its containers reach too, for a throwaway server.
#
# On Linux that is the gateway of Docker's bridge. On a Mac the bridge is inside Docker's VM, so it is this Mac's address
# on the network that it shares with its VMs, which the local network does not see. It is there while a VM of `container`
# or Tart runs. Nothing here falls back to an address on the local network, where others could reach the server.
set -euo pipefail

if [[ "$(uname -s)" != Darwin ]]; then
    exec docker network inspect bridge --format '{{(index .IPAM.Config 0).Gateway}}'
fi
address="$(ifconfig bridge100 inet 2>/dev/null | awk '$1 == "inet" { print $2; exit }' || true)"
if [[ -z "$address" ]]; then
    echo "live test: this Mac has no network with VMs now. Start one, such as with 'container system start' and a" \
        "container, or set KINHIN_LIVE_ADDRESS to an address of this Mac. Others on its network reach the server then." >&2
    exit 1
fi
echo "$address"
