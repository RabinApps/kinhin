#!/bin/bash
# Runs real jobs of a real GitLab with the real `kinhin`: a throwaway GitLab CE and this machine's Docker.
#
#   scripts/rust/gitlab-live-test.sh
#
#   KINHIN_GITLAB_IMAGE        the server, default gitlab/gitlab-ce:19.7.0-ce.0, such as gitlab/gitlab-ce:16.11.10-ce.0
#   KINHIN_LIVE_PORT           the server's port, default 3005
#   KINHIN_LIVE_CA             a file with certificates, as for scripts/rust/live-test.sh, which says when it is needed
#   KINHIN_LIVE_KEEP_IMAGES=1  keep the images it downloads and builds, so that the next run starts sooner
#
# It needs Linux, root, iptables and jq, about 5 GB of memory and 10 GB of disk. The server alone takes some minutes to
# start. It removes everything it made, also when it fails; only Docker's build cache and kinhin's firewall image stay.
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(uname -s)" != Linux || "$(id -u)" -ne 0 ]]; then
    echo "gitlab live test: needs Linux and root" >&2
    exit 1
fi
server_image="${KINHIN_GITLAB_IMAGE:-gitlab/gitlab-ce:19.7.0-ce.0}"
port="${KINHIN_LIVE_PORT:-3005}"
# Never kinhin-*: a kinhin that runs on this machine takes such a container for one of its own.
prefix=w1gl
server="$prefix-server"
runner_image="$prefix-runner"
# Looks public, which `isolation: strict` asks for. Only this machine sees it, on this port, during the run.
public=9.9.9.9
private="$(scripts/rust/live-test/address.sh)"
url="http://$public:$port"

if [[ -n "$(docker ps --all --quiet --filter "name=^$prefix")" ]]; then
    echo "gitlab live test: there are $prefix* containers already. Is another run going on? If not, remove them." >&2
    exit 1
fi

folder="$(mktemp -d /tmp/kh-gitlab.XXXXXX)"
support="$folder/support"
mkdir "$support" "$folder/home"
rules=()
daemon=
had_images="$(docker image ls --quiet --filter "reference=$server_image")"

cleanup() {
    local status=$? rule containers
    trap - EXIT
    set +e
    [[ -z "$daemon" ]] || kill -KILL "$daemon" 2>/dev/null
    for rule in ${rules[@]+"${rules[@]}"}; do
        # shellcheck disable=SC2086  # The rules are words without spaces.
        iptables --wait --table nat -D $rule
    done
    containers="$(docker ps --all --quiet --filter "name=^$prefix")"
    # shellcheck disable=SC2086  # One word per container.
    [[ -z "$containers" ]] || docker rm --force --volumes $containers >/dev/null
    if [[ "${KINHIN_LIVE_KEEP_IMAGES:-}" != 1 ]]; then
        docker image rm --force "$runner_image" >/dev/null 2>&1
        [[ -n "$had_images" ]] || docker image rm --force "$server_image" >/dev/null 2>&1
    fi
    rm -rf "$folder"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

began=$SECONDS
say() { printf '%5ds %s\n' "$((SECONDS - began))" "$*"; }
fail() {
    say "FAILED: $*" >&2
    jobs_now >&2 || true
    tail -n 40 "$folder/daemon.txt" >&2 || true
    exit 1
}
# until_so <seconds> <what> <command…>
until_so() {
    local end=$((SECONDS + $1)) what="$2"
    shift 2
    until "$@"; do
        ((SECONDS < end)) || fail "never: $what"
        sleep 1
    done
    say "$what"
}

cargo build --quiet --locked --package kinhin-cli
docker build --quiet --tag "$runner_image" scripts/rust/gitlab-live-test >/dev/null
scripts/rust/live-test/firewall.sh

docker run --detach --name "$server" --publish "$private:$port:$port" --shm-size 256m \
    --env GITLAB_OMNIBUS_CONFIG="external_url '$url'
        gitlab_rails['initial_root_password'] = '$(openssl rand -hex 16)'
        puma['worker_processes'] = 0
        sidekiq['concurrency'] = 5
        prometheus_monitoring['enable'] = false
        registry['enable'] = false
        gitlab_kas['enable'] = false" \
    "$server_image" >/dev/null
inside="$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$server")"
to_server="--destination $public --protocol tcp --dport $port --jump DNAT --to-destination $inside:$port"
for rule in "PREROUTING $to_server" "OUTPUT $to_server" \
    "POSTROUTING --destination $inside --protocol tcp --match conntrack --ctstate DNAT --jump MASQUERADE"; do
    # shellcheck disable=SC2086
    iptables --wait --table nat -A $rule
    rules+=("$rule")
done

is_up() { curl --silent --fail --noproxy '*' --max-time 5 --output /dev/null "$url/users/sign_in"; }
until_so 900 "the server answers at $url" is_up
docker cp --quiet scripts/rust/gitlab-live-test/tokens.rb "$server:/tmp/tokens.rb"

# One token in each file, never on the terminal. `fleet` may do what docs/forges.md asks for, and no more.
(umask 077; docker exec "$server" gitlab-rails runner /tmp/tokens.rb admin=api weak=read_api \
    fleet=create_runner,manage_runner,read_api >"$folder/tokens")
for name in admin weak fleet; do
    (umask 077; sed -n "s/^TOKEN $name //p" "$folder/tokens" >"$folder/$name")
    [[ -s "$folder/$name" ]] || fail "the server made no token"
done
rm "$folder/tokens"

api() {
    local method="$1" path="$2"
    shift 2
    curl --silent --show-error --fail --noproxy '*' --globoff --max-time 30 --request "$method" \
        --header @<(printf 'PRIVATE-TOKEN: %s' "$(<"$folder/admin")") "$url/api/v4/$path" "$@"
}
api POST projects --data name=live --data initialize_with_readme=true --data default_branch=main >/dev/null
project="$(api GET projects/root%2Flive | jq .id)"
api POST "projects/$project/repository/files/.gitlab-ci.yml" --data branch=main --data commit_message=ci \
    --data-urlencode content@scripts/rust/gitlab-live-test/ci.yml >/dev/null

jobs_now() { api GET "projects/$project/jobs?per_page=20" | jq -c '.[] | [.id, .name, .status, .runner.description]'; }
# Starts the pipeline with the job <name>, and prints its number.
dispatch() {
    jq --null-input --arg job "$1" --arg private "http://$private:$port" \
        '{variables: [{key: "JOB", value: $job}, {key: "PRIVATE_URL", value: $private}]}' |
        api POST "projects/$project/pipeline?ref=main" --header 'Content-Type: application/json' --data @- | jq .id
}
state() { api GET "projects/$project/jobs?per_page=20" | jq -r --arg name "$1" '[.[] | select(.name == $name)][0].status'; }
is_state() { [[ "$(state "$1")" == "$2" ]]; }
has_ended() { [[ "$(state "$1")" =~ ^(success|failed)$ ]]; }
trace() {
    local id
    id="$(api GET "projects/$project/jobs?per_page=20" | jq --arg name "$1" '[.[] | select(.name == $name)][0].id')"
    api GET "projects/$project/jobs/$id/trace"
}
runners() { api GET "projects/$project/runners?type=project_type" | jq -r '.[].description'; }
instances() { docker ps --all --filter "name=^$prefix-" --format '{{.Names}}' | grep --invert-match "^$server$" || true; }
# A server that does not answer shows no empty list.
is_empty() { local left; left="$(runners)" && [[ -z "$left$(instances)" ]]; }

# The program with its environment, in a file, so that a daemon in the background is the process that is signalled. The file
# `account` is a link to the token in use.
cat >"$folder/kinhin" <<EOF
#!/bin/bash
export HOME="$folder/home" KINHIN_SUPPORT_DIR="$support" KINHIN_INSTANCE_PREFIX="$prefix-"
export KINHIN_TOKEN_STORE=env KINHIN_TOKEN_LIVE="\$(<"$folder/account")"
unset HTTPS_PROXY https_proxy
exec "$PWD/target/debug/kinhin" "\$@"
EOF
chmod +x "$folder/kinhin"
use_token() { ln -sf "$folder/$1" "$folder/account"; }
# configure <isolation> [what else the account has] [what else the runtimes have]
configure() {
    cat >"$support/config.yaml" <<EOF
accounts: [{name: live, forge: gitlab, scope: root/live, instance: '$url', allow_insecure_http: true${2:-}}]
docker: {image: $runner_image, cpus: 1, memory_gb: 1}
image_updates: {mode: off}
runtimes: {default: docker, tart: {enabled: false}${3:-}}
reserve: {cpu: 0, memory_gb: 0, disk_gb: 0}
disk_gb: 1
isolation: $1
max_runners: 2
poll_interval: 10
EOF
}
answers() { "$folder/kinhin" status --json 2>/dev/null | jq --exit-status .daemonRunning >/dev/null; }
start() {
    "$folder/kinhin" daemon >"$folder/daemon.txt" 2>&1 &
    daemon=$!
    until_so 30 "the daemon answers" answers
}
finish() {
    "$folder/kinhin" stop >/dev/null || fail "kinhin stop"
    until_so 60 "nothing is left" is_empty
    kill -TERM "$daemon"
    wait "$daemon" || fail "the daemon ended with $?"
    daemon=
}
says() { grep --quiet --fixed-strings -- "$1" "$support/logs/kinhin.log"; }

say "== a token without the scopes is refused"
configure shared
use_token weak
start
until_so 30 "the log names the missing scopes" says "missing scopes: create_runner, manage_runner"
kill -TERM "$daemon"
wait "$daemon" || true

say "== jobs pass and fail, and one that no runner fits starts none"
use_token fleet
start
dispatch unfit >/dev/null
dispatch passes >/dev/null
dispatch fails >/dev/null
until_so 120 "the first job passed" is_state passes success
until_so 120 "the second one failed" is_state fails failed
until_so 60 "no container or runner is left" is_empty
for name in unfit untagged; do
    is_state "$name" pending || fail "a runner took the job $name"
done

say "== a job outlives its daemon"
dispatch long >/dev/null
until_so 60 "it runs" is_state long running
kill -KILL "$daemon"
wait "$daemon" 2>/dev/null || true
instance="$(instances)"
start
sleep 12
[[ -n "$instance" && "$(instances)" == "$instance" ]] || fail "the instance is '$(instances)' and was '$instance'"
until_so 120 "it passed" is_state long success
until_so 60 "no container or runner is left" is_empty

say "== a job outlives a server that hangs"
dispatch long >/dev/null
until_so 60 "it runs" is_state long running
docker pause "$server" >/dev/null
sleep 12
instance="$(instances)"
docker unpause "$server" >/dev/null
[[ -n "$instance" ]] || fail "its container is gone"
until_so 120 "it passed" is_state long success
until_so 60 "no container or runner is left" is_empty

say "== a cancelled job still cleans up"
pipeline="$(dispatch cancelled)"
until_so 60 "it runs" is_state cancelled running
sleep 5
api POST "projects/$project/pipelines/$pipeline/cancel" >/dev/null
until_so 180 "it is cancelled, and not only being cancelled" is_state cancelled canceled
# Before version 17, GitLab ends a cancelled job at once and runs no after_script.
if (("$(api GET version | jq -r '.version | split(".")[0]')" >= 17)); then
    [[ "$(trace cancelled)" == *"cleaned up"* ]] || fail "its after_script did not run"
fi
until_so 60 "no container or runner is left" is_empty
finish

say "== jobs run on the machine itself, with the runner that kinhin downloads"
# Through the proxy of this environment, if there is one, unlike all that goes to the server.
HOME="$folder/home" KINHIN_SUPPORT_DIR="$support" KINHIN_TOKEN_STORE=env \
    target/debug/kinhin setup repair host-agent >"$folder/repair.txt" 2>&1 || { cat "$folder/repair.txt" >&2; fail "no runner"; }
say "$("$support/host-runner/gitlab-runner" --version | head -n 1)"
configure shared ", isolation: shared" ", routes: [{pattern: root/live, runtime: host, consent: true}]"
start
dispatch machine >/dev/null
until_so 60 "it runs" is_state machine running
[[ -z "$(instances)" ]] || fail "it runs in a container"
until_so 120 "it passed" is_state machine success
until_so 60 "no runner is left" is_empty
[[ -z "$(pgrep -f -x 'sleep 600.75')" ]] || fail "what the job left running goes on"
finish

say "== a strict job is shut in"
configure strict
start
dispatch strict >/dev/null
until_so 120 "it ended" has_ended strict
is_state strict success || { trace strict >&2; fail "it reached what it must not, or did not run"; }
until_so 60 "no container or runner is left" is_empty

say "== a token that is revoked costs no job, and is reported"
dispatch long >/dev/null
until_so 60 "it runs" is_state long running
docker exec "$server" gitlab-rails runner "PersonalAccessToken.find_by_token('$(<"$folder/fleet")').revoke!"
refused() { [[ "$("$folder/kinhin" status --json)" =~ (refused|rejected|401) ]]; }
until_so 60 "the status says that the token is refused" refused
until_so 120 "the job passed" is_state long success

for name in fleet weak; do
    if says "$(<"$folder/$name")"; then fail "the log shows a token"; fi
done
say "gitlab live test: passed on $server_image"
