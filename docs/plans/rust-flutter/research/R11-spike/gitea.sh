#!/bin/bash
# Starts a throwaway Gitea with one admin, a `demo` repository and 200 empty ones, and writes the admin's token.
#
# Usage: gitea.sh <address containers and this host both reach> <token file>
#   GITEA_IMAGE   default gitea/gitea:1.26.4
#
# The container is not named kinhin-*: a starting kinhin daemon takes such a container for one of its own runners and
# deletes it.
set -euo pipefail
address="${1:?usage: gitea.sh <address> <token file>}"
token_file="${2:?usage: gitea.sh <address> <token file>}"
name=baseline-gitea
url="http://$address:3000"
export NO_PROXY="$address" no_proxy="$address"

docker run -d --name "$name" -p "$address:3000:3000" \
    -e GITEA__security__INSTALL_LOCK=true -e GITEA__server__ROOT_URL="$url/" -e GITEA__server__DOMAIN="$address" \
    -e GITEA__actions__ENABLED=true -e GITEA__database__DB_TYPE=sqlite3 \
    -e GITEA__service__DISABLE_REGISTRATION=true "${GITEA_IMAGE:-gitea/gitea:1.26.4}" >/dev/null
for _ in $(seq 60); do
    curl -sf "$url/api/healthz" >/dev/null && break
    sleep 1
done
docker exec -u 1000 "$name" gitea admin user create --admin --username bench --password "Bench-$(openssl rand -hex 8)" \
    --email bench@example.com --must-change-password=false
(umask 077; docker exec -u 1000 "$name" gitea admin user generate-access-token --username bench --scopes all --raw \
    | tail -1 >"$token_file")

create() {
    curl -sf -o /dev/null -X POST "$url/api/v1/user/repos" -H "Authorization: token $(cat "$token_file")" \
        -H 'Content-Type: application/json' -d "$1"
}
create '{"name":"demo","auto_init":true,"default_branch":"main"}'
for index in $(seq -w 1 200); do create "{\"name\":\"repo-$index\"}"; done
echo "Gitea is at $url"
