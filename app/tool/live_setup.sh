#!/bin/bash
# Sets kinhin up for real, from a machine with nothing to a job that ran: the app's own wizard (tool/live_setup_test.dart),
# the real `kinhin` of the Rust workspace, a throwaway Gitea and this machine's Docker.
#
#   KINHIN_RS=…/target/debug/kinhin app/tool/live_setup.sh
#
#   KINHIN_LIVE_ADDRESS   an address of this machine that containers reach too, default see
#                         scripts/rust/live-test/address.sh
#   KINHIN_LIVE_PORT      the server's port there, default 3002
#
# It removes every container and image that it made, also when it fails; only Docker's build cache stays.
set -euo pipefail

cd "$(dirname "$0")/.."
: "${KINHIN_RS:?the kinhin to test}"
export KINHIN_RS
# The test takes the socket of Docker from it.
DOCKER_HOST="${DOCKER_HOST:-$(docker context inspect --format '{{.Endpoints.docker.Host}}')}"
export DOCKER_HOST

# Never kinhin-*: a kinhin that runs on this machine takes such a container for one of its own.
server=setup-live-server
export KINHIN_LIVE_IMAGE=setup-live-runner:latest
address="${KINHIN_LIVE_ADDRESS:-$(../scripts/rust/live-test/address.sh)}"
port="${KINHIN_LIVE_PORT:-3002}"
export KINHIN_LIVE_URL="http://$address:$port"

if [[ -n "$(docker ps --all --quiet --filter "name=^$server$" --filter "name=^try-")" ]]; then
    echo "live setup: there are $server or try-* containers already. Is another run going on? If not, remove them." >&2
    exit 1
fi

folder="$(mktemp -d)"
cleanup() {
    local status=$? runners
    trap - EXIT
    set +e
    runners="$(docker ps --all --quiet --filter "name=^try-")"
    # shellcheck disable=SC2086  # One word per container.
    docker rm --force --volumes "$server" $runners >/dev/null 2>&1
    docker image rm "$KINHIN_LIVE_IMAGE" >/dev/null 2>&1
    rm -rf "$folder"
    exit "$status"
}
trap cleanup EXIT

docker build --quiet --tag "$KINHIN_LIVE_IMAGE" ../scripts/rust/live-test >/dev/null
docker run --detach --name "$server" --publish "$address:$port:3000" \
    --env GITEA__security__INSTALL_LOCK=true --env "GITEA__server__ROOT_URL=$KINHIN_LIVE_URL/" \
    --env "GITEA__server__DOMAIN=$address" --env GITEA__database__DB_TYPE=sqlite3 \
    --env GITEA__service__DISABLE_REGISTRATION=true --env GITEA__actions__ENABLED=true \
    gitea/gitea:1.26.4 >/dev/null
for _ in $(seq 60); do
    curl -sf --noproxy '*' --max-time 2 "$KINHIN_LIVE_URL/api/healthz" >/dev/null && break
    sleep 1
done
in_server() { docker exec --user 1000 "$server" gitea "$@"; }
in_server admin user create --admin --username live --password "Live-$(openssl rand -hex 8)" \
    --email live@example.com --must-change-password=false >/dev/null
export KINHIN_LIVE_TOKEN="$folder/token"
(umask 077; in_server admin user generate-access-token --username live --scopes all --raw | tail -n 1 >"$KINHIN_LIVE_TOKEN")

flutter test --reporter expanded tool/live_setup_test.dart
