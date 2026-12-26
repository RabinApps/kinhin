#!/bin/bash
# Runs real jobs in real Windows containers: the real `kinhin`, a throwaway Gitea and this PC's Docker.
#
#   scripts/rust/windows-container-test.sh      in Git Bash, as an administrator
#
#   KINHIN_LIVE_PORT        the server's port, default 3001
#   KINHIN_LIVE_KEEP_IMAGE=1   keep the image that it makes, so that the next run starts sooner
#
# It needs Windows with Hyper-V, a Docker that runs Windows containers, Rust, and `jq` and `curl`. The image takes several GB
# and some minutes. It removes everything it made, also when it fails; Microsoft's image stays. CI runs it on GitHub's
# Windows machine (rust.yml, "Windows containers").
set -euo pipefail

cd "$(dirname "$0")/../.."

case "$(uname -s)" in
    MINGW* | MSYS*) ;;
    *) echo "windows container test: this needs a Windows PC, in Git Bash" >&2; exit 1 ;;
esac
# Git Bash would take an argument that starts with a slash for a path. So programs of Windows get "$native", not "$folder".
export MSYS_NO_PATHCONV=1

version=1.26.4
port="${KINHIN_LIVE_PORT:-3001}"
# Never kinhin-*: a kinhin that runs on this PC takes such a container for one of its own.
prefix=krtwin-
image=krtlive-windows
rule="kinhin windows container test"
# Containers reach the PC there.
address="$(docker network inspect nat --format '{{(index .IPAM.Config 0).Gateway}}')"
url="http://$address:$port"
folder="$(mktemp -d)"
native="$(cygpath -m "$folder")"
kinhin=
server=
daemon=

say() { printf '%4ss %s\n' "$SECONDS" "$*"; }

containers() { docker ps --all --quiet --filter "name=$prefix"; }

cleanup() {
    local status=$?
    trap - EXIT
    set +e
    if [[ $status -ne 0 ]]; then
        echo "--- the log of the daemon"
        tail -n 80 "$folder/daemon.txt"
        echo "--- the log of the server"
        tail -n 20 "$folder/server.txt"
        for container in $(containers); do
            echo "--- the runner in $container"
            docker exec "$container" cmd /c type 'C:\gitea-runner\run.log'
        done
    fi
    [[ -z "$daemon" ]] || kill -KILL "$daemon" 2>/dev/null
    [[ -z "$server" ]] || kill -KILL "$server" 2>/dev/null
    # shellcheck disable=SC2046  # One word per container.
    [[ -z "$(containers)" ]] || docker rm --force $(containers) >/dev/null
    [[ "${KINHIN_LIVE_KEEP_IMAGE:-}" = 1 ]] || docker image rm --force "$image" >/dev/null 2>&1
    netsh advfirewall firewall delete rule name="$rule" >/dev/null
    # Windows lets go of the files of a program a little after it ended.
    sleep 2
    rm -rf "$folder"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ -n "$(containers)" ]]; then
    echo "windows container test: there are $prefix* containers already. Is another run going on?" >&2
    exit 1
fi

say "building kinhin"
cargo build --locked --quiet --package kinhin-cli
kinhin="$PWD/target/debug/kinhin.exe"

say "starting Gitea $version at $url"
program="gitea-$version-windows-4.0-amd64.exe"
curl --fail --silent --show-error --location --retry 3 --remote-name-all --output-dir "$native" \
    "https://dl.gitea.com/gitea/$version/$program" "https://dl.gitea.com/gitea/$version/$program.sha256"
(cd "$folder" && sha256sum --check --quiet "$program.sha256")
mkdir "$folder/gitea" "$folder/support" "$folder/home"
cat >"$folder/gitea/app.ini" <<EOF
WORK_PATH = $native/gitea
[server]
HTTP_ADDR = 0.0.0.0
HTTP_PORT = $port
ROOT_URL = $url/
[database]
DB_TYPE = sqlite3
PATH = $native/gitea/gitea.db
[security]
INSTALL_LOCK = true
[service]
DISABLE_REGISTRATION = true
[actions]
ENABLED = true
EOF
gitea() { "$folder/$program" --config "$native/gitea/app.ini" "$@"; }
netsh advfirewall firewall add rule name="$rule" dir=in action=allow protocol=TCP localport="$port" >/dev/null
# Not with the function: that would be a shell of its own, and to kill it leaves the server.
"$folder/$program" --config "$native/gitea/app.ini" web >"$folder/server.txt" 2>&1 &
server=$!

# Waits up to $1 seconds until the rest of the arguments succeed.
until_so() {
    local limit=$((SECONDS + $1))
    shift
    until "$@"; do
        if [[ $SECONDS -ge $limit ]]; then
            echo "windows container test: never: $*" >&2
            return 1
        fi
        sleep 2
    done
}
until_so 60 curl --silent --fail --output "$native/health" --max-time 2 "$url/api/healthz"
gitea admin user create --admin --username live --password "Live-$RANDOM$RANDOM$RANDOM" --email live@example.com \
    --must-change-password=false >/dev/null
token="$(gitea admin user generate-access-token --username live --scopes all --raw | tail -n 1 | tr -d '\r')"

api() {
    local method="$1" path="$2"
    shift 2
    curl --silent --show-error --fail-with-body --max-time 20 --request "$method" --header "Authorization: token $token" \
        --header 'Content-Type: application/json' "$url/api/v1/$path" "$@"
}
api POST user/repos --data '{"name": "win", "auto_init": true, "default_branch": "main"}' >/dev/null

# Adds the workflow $1, whose text is on standard input.
workflow() {
    jq --null-input --arg content "$(base64 --wrap 0)" '{content: $content, message: "a workflow"}' |
        api POST "repos/live/win/contents/.gitea/workflows/$1.yml" --data @- >/dev/null
}
dispatch() { api POST "repos/live/win/actions/workflows/$1.yml/dispatches" --data '{"ref": "main"}'; }
# What the server says about the job $1: its status, how it ended and its runner.
job() {
    api GET 'repos/live/win/actions/jobs?limit=50' |
        jq --raw-output --arg name "$1" '.jobs | map(select(.name == $name)) | max_by(.id) // {} |
            [.status, .conclusion, .runner_name] | map(. // "") | join(" ")' | tr -d '\r'
}
has_ended() { [[ "$(job "$1")" = "completed $2 "* ]]; }
is_running() { [[ "$(job "$1")" = "in_progress "* ]]; }
has_no_container() { [[ -z "$(containers)" ]]; }

workflow works <<'EOF'
on: workflow_dispatch
jobs:
  works:
    runs-on: kinhin-docker
    steps:
      - uses: actions/checkout@v4
      - shell: powershell
        run: |
          if (-not (Test-Path README.md)) { throw 'nothing was checked out' }
          if ((Get-Content C:\provisioned.txt) -ne 'by the script') { throw 'the script of the user did not run' }
          [Environment]::OSVersion.VersionString
          node --version
      - shell: bash
        run: git log --oneline -1
      - shell: cmd
        run: ver
EOF
workflow fails <<'EOF'
on: workflow_dispatch
jobs:
  fails:
    runs-on: kinhin-docker
    steps:
      - shell: powershell
        run: exit 3
EOF
for name in long new; do
    workflow "$name" <<EOF
on: workflow_dispatch
concurrency:
  group: one
  cancel-in-progress: true
jobs:
  $name:
    runs-on: kinhin-docker
    steps:
      - shell: powershell
        run: |
          'a line of ' + '$name'
          Start-Sleep -Seconds 60
EOF
done

echo "Set-Content -LiteralPath C:\\provisioned.txt -Value 'by the script'" >"$folder/provision.ps1"
cat >"$folder/support/config.yaml" <<EOF
accounts: [{name: live, forge: gitea, scope: live/win, instance: '$url', allow_insecure_http: true}]
docker: {image: $image, platform: windows/amd64, cpus: 2, memory_gb: 4, provision_script: '$native/provision.ps1'}
image_updates: {mode: off}
runtimes: {default: docker, tart: {enabled: false}}
reserve: {cpu: 0, memory_gb: 0, disk_gb: 0}
disk_gb: 1
isolation: shared
max_runners: 1
poll_interval: 10
EOF
export KINHIN_SUPPORT_DIR="$native/support" KINHIN_INSTANCE_PREFIX="$prefix" KINHIN_TOKEN_STORE=env KINHIN_TOKEN_LIVE="$token"

say "making an image"
"$kinhin" image prepare --docker --target "$image"

is_alive() { "$kinhin" status --quiet >/dev/null 2>&1; }
start_daemon() {
    "$kinhin" daemon >>"$folder/daemon.txt" 2>&1 &
    daemon=$!
    until_so 60 is_alive
}
start_daemon

say "a job that works, and one that fails"
dispatch works
until_so 600 has_ended works success
dispatch fails
until_so 600 has_ended fails failure
until_so 120 has_no_container

say "a job that outlives its daemon"
dispatch long
until_so 600 is_running long
runner="$(job long)"
runner="${runner##* }"
[[ "$(docker inspect --format '{{.HostConfig.Isolation}}' "$runner")" = hyperv ]]
shows_line() { "$kinhin" pipeline --log "$runner" 2>/dev/null | grep --quiet 'a line of long'; }
until_so 50 shows_line
kill -KILL "$daemon"
start_daemon
until_so 300 has_ended long success
[[ "$(job long)" = "completed success $runner" ]]
until_so 120 has_no_container

say "a job that is cancelled"
dispatch long
until_so 600 is_running long
dispatch new
until_so 120 has_ended long cancelled
until_so 600 has_ended new success

"$kinhin" stop
until_so 120 has_no_container
[[ "$(api GET repos/live/win/actions/runners | jq '.runners | length')" = 0* ]]
say "all of it passed"
