#!/bin/bash
# Runs real jobs with the real `kinhin`: a throwaway Gitea or Forgejo and this machine's Docker
# (crates/kinhin-cli/tests/live).
#
#   scripts/rust/live-test.sh [test options]    such as `strict` (only that scenario) or `--test-threads=1`
#
#   KINHIN_LIVE_SERVER_IMAGE   the server, default gitea/gitea:1.26.4. It also passes on Forgejo 11 and 15, such as
#                              data.forgejo.org/forgejo/forgejo:15. What an older Forgejo cannot do is checked as such:
#                              see lists_runners and holds_runners_to_one_job in tests/live/server.rs
#   RUST_TEST_THREADS          how many scenarios run at once, default 2
#   KINHIN_LIVE_ADDRESS        an address of this machine that containers reach too, default see live-test/address.sh
#   KINHIN_LIVE_PORT           the server's port there, default 3001
#   KINHIN_LIVE_CA             a file with certificates, for a network whose proxy opens TLS connections. kinhin cannot
#                              build its firewall image there, so the script does, with these certificates
#   KINHIN_LIVE_MINUTES        how long the scenario `long::` runs jobs in one fleet, to see whether it grows. Without it, it
#                              is skipped. It needs Gitea, and about 100 to say anything
#   KINHIN_LIVE_KEEP_IMAGES=1  keep the images it downloads and builds, so that the next run starts sooner
#
# Some scenarios run jobs on this machine itself, as the user who runs this. All they do is sleep, print and write in the
# folder of the run.
#
# It removes everything it made, also when it fails; only Docker's build cache stays. The scenarios with a full disk and
# with `isolation: strict` need root on Linux, for a small disk and for an address that only exists on this machine.
# Without it they say that they are skipped.
set -euo pipefail

cd "$(dirname "$0")/../.."

server_image="${KINHIN_LIVE_SERVER_IMAGE:-gitea/gitea:1.26.4}"
port="${KINHIN_LIVE_PORT:-3001}"
# Never kinhin-*: a kinhin that runs on this machine takes such a container for one of its own.
prefix=w1live
server="$prefix-server"
runner_image="$prefix-runner"
# Looks public, which `isolation: strict` asks for. Only this machine sees it, on this port, during the run.
public=9.9.9.9
address="${KINHIN_LIVE_ADDRESS:-$(scripts/rust/live-test/address.sh)}"
url="http://$address:$port"

if [[ -n "$(docker ps --all --quiet --filter "name=^$prefix")" ]]; then
    echo "live test: there are $prefix* containers already. Is another run going on? If not, remove them:" >&2
    docker ps --all --filter "name=^$prefix" >&2
    exit 1
fi

# Short, because the path of a socket has to be. The scenarios have their files here too.
folder="$(mktemp -d /tmp/kh-live.XXXXXX)"
rules=()
tests=

# The images that a run can add, as far as they are there. kinhin builds the last one for `isolation: strict`.
images() {
    local image
    for image in "$runner_image" "$server_image"; do
        if docker image inspect "$image" >/dev/null 2>&1; then echo "$image"; fi
    done
    docker image ls --format '{{.Repository}}:{{.Tag}}' kinhin-firewall
}
images | sort >"$folder/images"

nat() {
    # shellcheck disable=SC2086  # The rules are words without spaces.
    iptables --wait --table nat $1 $2
}

cleanup() {
    local status=$? rule containers
    trap - EXIT
    set +e
    # Their daemons and their small disk are left when they were interrupted.
    if [[ -n "$tests" ]]; then
        kill -KILL -- "-$tests" 2>/dev/null
        wait "$tests" 2>/dev/null
    fi
    # Runners on this machine itself outlive their daemon. What looks after them ends their jobs.
    pkill -KILL -f "^$folder/.*/host-runner/"
    mount | awk -v folder="$folder/" 'index($3, folder) == 1 { print $3 }' | while read -r disk; do
        umount -l "$disk"
    done
    for rule in ${rules[@]+"${rules[@]}"}; do nat -D "$rule"; done
    containers="$(docker ps --all --quiet --filter "name=^$prefix")"
    # shellcheck disable=SC2086  # One word per container.
    [[ -z "$containers" ]] || docker rm --force --volumes $containers >/dev/null
    if [[ "${KINHIN_LIVE_KEEP_IMAGES:-}" != 1 ]]; then
        images | sort | comm -13 "$folder/images" - | while read -r image; do
            docker image rm --force "$image" >/dev/null
        done
    fi
    rm -rf "$folder"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

docker build --quiet --tag "$runner_image" scripts/rust/live-test >/dev/null
# The same runner for jobs on this machine itself. It is a static program.
docker create --name "$prefix-program" "$runner_image" >/dev/null
docker cp --quiet "$prefix-program:/opt/gitea-runner/gitea-runner" "$folder/gitea-runner"
docker rm "$prefix-program" >/dev/null

# The same sources and tag as in crates/kinhin-runtimes/src/firewall/image.rs, which then has nothing to build.
if [[ -n "${KINHIN_LIVE_CA:-}" ]]; then
    mkdir "$folder/firewall"
    cp firewall/Dockerfile firewall/go.mod firewall/go.sum firewall/main.go "$folder/firewall"
    cp "$KINHIN_LIVE_CA" "$folder/firewall/ca.crt"
    tag="$(cd firewall && {
        for file in Dockerfile go.mod go.sum; do printf '%s\0' "$file"; cat "$file"; printf '\0'; done
        printf 'main.go\0'; cat main.go
    } | openssl dgst -sha256 -r | cut -c1-16)"
    awk '{ print } /^WORKDIR / { print "COPY ca.crt /etc/ssl/certs/ca-certificates.crt" }' firewall/Dockerfile |
        docker build --quiet --file - --target helper --tag "kinhin-firewall:$tag" "$folder/firewall" >/dev/null
fi

# A runner that dies without a word counts as lost after 40 seconds instead of 10 minutes.
docker run --detach --name "$server" --publish "$address:$port:3000" \
    --env GITEA__security__INSTALL_LOCK=true --env GITEA__server__ROOT_URL="$url/" \
    --env GITEA__server__DOMAIN="$address" --env GITEA__database__DB_TYPE=sqlite3 \
    --env GITEA__service__DISABLE_REGISTRATION=true --env GITEA__actions__ENABLED=true \
    --env GITEA__actions__ZOMBIE_TASK_TIMEOUT=40s --env GITEA__cron_0x2E_stop_zombie_tasks__SCHEDULE="@every 10s" \
    "$server_image" >/dev/null
is_up=0
for _ in $(seq 60); do
    if curl --silent --fail --noproxy '*' --max-time 2 "$url/api/healthz" >/dev/null; then is_up=1; break; fi
    sleep 1
done
if [[ $is_up -eq 0 ]]; then
    echo "live test: the server does not answer at $url" >&2
    docker logs --tail 30 "$server" >&2
    exit 1
fi
# Forgejo names its command after itself.
in_server() {
    docker exec --user 1000 "$server" sh -c 'command=$(command -v forgejo || command -v gitea); "$command" "$@"' sh "$@"
}
in_server admin user create --admin --username live --password "Live-$(openssl rand -hex 8)" \
    --email live@example.com --must-change-password=false >/dev/null
(umask 077; in_server admin user generate-access-token --username live --scopes all --raw | tail -n 1 >"$folder/token")

public_url=
if [[ "$(uname -s)" = Linux && "$(id -u)" -eq 0 ]] && command -v iptables >/dev/null 2>&1; then
    inside="$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$server")"
    # The last one makes the server answer a container on its own network through this machine, which undoes the change.
    to_server="--destination $public --protocol tcp --dport $port --jump DNAT --to-destination $inside:3000"
    for rule in "PREROUTING $to_server" "OUTPUT $to_server" \
        "POSTROUTING --destination $inside --protocol tcp --match conntrack --ctstate DNAT --jump MASQUERADE"; do
        nat -A "$rule"
        rules+=("$rule")
    done
    public_url="http://$public:$port"
fi

# The daemons get a home of their own, where `docker` does not find the context that is in use here, such as that of Docker
# Desktop.
DOCKER_HOST="${DOCKER_HOST:-$(docker context inspect --format '{{.Endpoints.docker.Host}}')}"
export DOCKER_HOST

echo "live test: $server_image is at $url"
export KINHIN_LIVE_PREFIX="$prefix" KINHIN_LIVE_SERVER="$server" KINHIN_LIVE_IMAGE="$runner_image" \
    KINHIN_LIVE_URL="$url" KINHIN_LIVE_PUBLIC_URL="$public_url" KINHIN_LIVE_FOLDER="$folder" \
    KINHIN_LIVE_HOST_RUNNER="$folder/gitea-runner"
# Not as an argument, which could then not be given again.
export RUST_TEST_THREADS="${RUST_TEST_THREADS:-2}"
# In a process group of their own and waited for, so that a signal to this script ends them at once.
set -m
cargo test --locked --package kinhin-cli --test live -- --ignored --nocapture "$@" &
tests=$!
set +m
wait "$tests"
