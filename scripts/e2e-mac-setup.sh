#!/bin/bash
# Set up a Mac as the dedicated `kinhin-e2e` GitHub Actions runner the e2e suite needs (docs/e2e-runner-mac.md).
#
#   scripts/e2e-mac-setup.sh check                    read-only report (the default when no command is given)
#   scripts/e2e-mac-setup.sh create-user              make the standard runner user (needs an admin account)
#   scripts/e2e-mac-setup.sh prepare                  install tools, start the runtimes (run as the runner user)
#   scripts/e2e-mac-setup.sh register                 download, register and start the runner (run as the runner user)
#   scripts/e2e-mac-setup.sh status                   read-only: runner state and recent e2e runs
#   scripts/e2e-mac-setup.sh token                    print a one-hour runner token (needs an admin account)
#   scripts/e2e-mac-setup.sh unregister               stop the runner and remove it from GitHub
#   scripts/e2e-mac-setup.sh verify --tier quick      dispatch e2e.yml and watch it (runs code on this Mac)
#
# Add --dry-run to anything that changes the Mac: every command is printed and nothing runs.
#
# The work is split over two sessions because Docker Desktop, the Apple container system, Tart images and the
# runner's login item all belong to a macOS user: `create-user` runs in your admin account, `prepare` and
# `register` run in the runner account after one GUI login. `check`, `status` and `verify` work from either.
#
# The runner account never needs a `gh` login: mint a token with `token` in an admin account and pipe it into
# `register --token-stdin` (or `unregister --token-stdin`, with `token --remove`). A login there would let any
# job on this Mac act as that administrator.
#
# What it deliberately does not do: install Xcode, turn on automatic login, change a running fleet's reserve,
# run scripts/e2e.sh locally, edit the schedules in .github/workflows/e2e.yml, or touch an existing kinhin,
# Tart, Docker or Apple container workload. The registration token is short-lived and never printed or stored.
# See docs/e2e-runner-mac.md for the reasoning, the security notes and the cleanup steps.
set -euo pipefail

# Homebrew first: a fresh user account starts with the system PATH only.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

say() { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
    cat >&2 <<'EOF'
usage: scripts/e2e-mac-setup.sh <check|create-user|prepare|register|status|token|unregister|verify> [options]

  --dry-run                print every command, change nothing (check and status are always read-only)
  --yes                    do not ask before a step that changes the Mac
  --token-stdin            read the runner token from stdin (`register` and `unregister`) instead of minting it
  --remove                 with `token`: print a removal token for `unregister` instead of a registration token
  --user NAME              the macOS runner account (default kinhin-e2e)
  --repo OWNER/NAME        GitHub repository (default RabinApps/kinhin, or GITHUB_REPOSITORY)
  --runner-name NAME       the runner's name on GitHub (default <hostname>-e2e)
  --labels LIST            runner labels (default kinhin-e2e)
  --no-docker              skip Docker Desktop in `prepare`
  --pull-tart-bases        pull the two Tart base images (tens of GB) in `prepare`
  --tier quick|local       the tier `verify` dispatches (default quick)
  -h, --help               this text
EOF
    exit "${1:-2}"
}

command="check"
dry=0
assume_yes=0
user=kinhin-e2e
repo="${GITHUB_REPOSITORY:-RabinApps/kinhin}"
runner_name=""
labels=kinhin-e2e
want_docker=1
pull_tart_bases=0
tier=quick
token_stdin=0
token_remove=0

while (( $# )); do
    case "$1" in
        check|create-user|prepare|register|status|token|unregister|verify) command=$1 ;;
        --dry-run) dry=1 ;;
        --yes) assume_yes=1 ;;
        --token-stdin) token_stdin=1 ;;
        --remove) token_remove=1 ;;
        --no-docker) want_docker=0 ;;
        --pull-tart-bases) pull_tart_bases=1 ;;
        --user|--repo|--runner-name|--labels|--tier)
            (( $# >= 2 )) || { echo "$1 needs a value" >&2; usage; }
            case "$1" in
                --user) user=$2 ;;
                --repo) repo=$2 ;;
                --runner-name) runner_name=$2 ;;
                --labels) labels=$2 ;;
                --tier) tier=$2 ;;
            esac
            shift ;;
        -h|--help) usage 0 ;;
        *) echo "unknown argument: $1" >&2; usage ;;
    esac
    shift
done

[[ $tier == quick || $tier == local ]] || die "--tier must be quick or local"
[[ $repo == */* ]] || die "--repo needs OWNER/NAME"

# The workflow requires the kinhin-e2e label, so keep it when the operator adds more.
case ",$labels," in
    *,kinhin-e2e,*) ;;
    *) labels="kinhin-e2e,$labels" ;;
esac

runner_name="${runner_name:-$(hostname -s)-e2e}"
runner_home="$HOME/actions-runner-e2e"

# The Apple cap for running macOS VMs on one Mac; see docs/e2e-testing.md.
macos_vm_cap=2

# --- helpers -------------------------------------------------------------------------------------

# confirm PROMPT: ask before a step that changes the Mac. --yes and --dry-run skip the question.
confirm() {
    (( dry )) && return 0
    (( assume_yes )) && return 0
    local answer
    printf '%s [y/N] ' "$1"
    read -r answer
    [[ $answer == y || $answer == Y || $answer == yes ]]
}

# run CMD...: print and run, or print only under --dry-run.
run() {
    if (( dry )); then
        say "[dry-run] $*"
        return 0
    fi
    say "$*"
    "$@"
}

# brew_install FORMULA: install when the command is absent.
brew_install() {
    local formula=$1 binary=${2:-$1}
    if command -v "$binary" >/dev/null 2>&1; then
        say "$binary already installed"
        return 0
    fi
    command -v brew >/dev/null 2>&1 || die "brew not found; install Homebrew from https://brew.sh as this user first"
    run brew install "$formula"
}

# wait_for DESCRIPTION TIMEOUT_SECONDS CMD...: poll until the command succeeds.
wait_for() {
    local what=$1 limit=$2
    shift 2
    local i=0
    if (( dry )); then
        say "[dry-run] would wait (${limit}s) for: $*"
        return 0
    fi
    while ! "$@" >/dev/null 2>&1; do
        i=$((i + 2))
        if (( i >= limit )); then
            return 1
        fi
        sleep 2
    done
    say "$what is up"
    return 0
}

# count_running_tart_vms: how many VMs are running for this user (Apple caps macOS ones at two).
count_running_tart_vms() {
    command -v tart >/dev/null 2>&1 || { echo 0; return; }
    tart list --source local 2>/dev/null | awk 'NR > 1 && $NF == "running" { n++ } END { print n + 0 }'
}

# count_containers PATTERN: running containers of one runtime whose text matches PATTERN.
count_containers() {
    local pattern=$1 total=0 n=0
    if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        n=$(docker ps --format '{{.Names}} {{.Image}}' 2>/dev/null | grep -c "$pattern" || true)
        total=$((total + n))
    fi
    if command -v container >/dev/null 2>&1; then
        n=$(container list 2>/dev/null | grep -c "$pattern" || true)
        total=$((total + n))
    fi
    echo "$total"
}

# lan_address: this Mac's LAN address; containers cannot reach the host's localhost.
lan_address() {
    local iface addr
    iface=$(route -n get default 2>/dev/null | awk '/interface:/{ print $2 }')
    [[ -n $iface ]] || { echo ""; return; }
    addr=$(ipconfig getifaddr "$iface" 2>/dev/null)
    echo "${addr:-}"
}

# gh_admin: "yes", "no" or "unknown" for this repository.
gh_admin() {
    command -v gh >/dev/null 2>&1 || { echo unknown; return; }
    gh auth status >/dev/null 2>&1 || { echo unknown; return; }
    local permission
    permission=$(gh repo view "$repo" --json viewerPermission --jq .viewerPermission 2>/dev/null || true)
    case "$permission" in
        ADMIN) echo yes ;;
        "") echo unknown ;;
        *) echo no ;;
    esac
}

# runner_group_state: "ok" when no runner group allows all repositories, "public:<names>" when one does,
# "unknown" when this account cannot read the setting (it needs organization admin, not repository admin).
runner_group_state() {
    local org=${repo%%/*} names
    command -v gh >/dev/null 2>&1 || { echo unknown; return; }
    names=$(gh api "orgs/$org/actions/runner-groups" \
        --jq '[.runner_groups[] | select(.visibility == "all") | .name] | join(", ")' 2>/dev/null) \
        || { echo unknown; return; }
    if [[ -n $names ]]; then
        echo "public:$names"
    else
        echo ok
    fi
}

# registered_runner WANT: one line per runner that carries every label in the comma list WANT: NAME|STATUS|LABELS.
# Returns 2 when the list cannot be read, so a caller cannot report an API failure as "no runner registered".
registered_runner() {
    local want=$1 list
    command -v gh >/dev/null 2>&1 || { echo "gh is not installed, so the runner list is unknown" >&2; return 2; }
    list=$(gh api "repos/$repo/actions/runners" \
        --jq ".runners[] | \"\(.name)|\(.status)|\([.labels[].name] | join(\",\"))\"" 2>/dev/null) || {
        echo "cannot read the runners of $repo; check gh auth and the network" >&2
        return 2
    }
    awk -F'|' -v want="$want" '
        BEGIN { n = split(want, needs, ",") }
        {
            have = "," $3 ","
            for (i = 1; i <= n; i++) if (index(have, "," needs[i] ",") == 0) next
            print
        }' <<< "$list"
    return 0
}

# runner_configured: the agent name in $runner_home/.runner, or "" when that folder holds no configuration.
# config.sh refuses to run while this file exists, so register and unregister check it first.
runner_configured() {
    [[ -f $runner_home/.runner ]] || return 0
    command -v jq >/dev/null 2>&1 || { echo ""; return 0; }
    jq -r '.agentName // ""' "$runner_home/.runner" 2>/dev/null || echo ""
}

# read_token: print one non-empty line from stdin. Never printed to logs or stored.
# Return nonzero on any failed read (including partial input at EOF) or an empty line.
# Callers must check the status because this runs in a subshell.
read_token() {
    local token=""
    IFS= read -r token || return 1
    [[ -n $token ]] || return 1
    printf '%s' "$token"
}

# xcode_state: "xcode" with a full Xcode, "clt" with the Command Line Tools only, "none" without either.
xcode_state() {
    local path
    path=$(xcode-select -p 2>/dev/null || true)
    case "$path" in
        *Xcode.app*) echo xcode ;;
        *CommandLineTools*) echo clt ;;
        *) echo none ;;
    esac
}

# --- check ---------------------------------------------------------------------------------------

report_problems=0

# check_item LEVEL LABEL DETAIL: ok, warn or fail; only fail makes the command exit 1.
check_item() {
    local level=$1 label=$2 detail=$3
    printf '%-4s %-28s %s\n' "$level" "$label" "$detail"
    [[ $level == fail ]] && report_problems=$((report_problems + 1))
    return 0
}

cmd_check() {
    say "checking this Mac for the kinhin-e2e runner (repo $repo)"

    local arch version
    arch=$(uname -m)
    if [[ $arch == arm64 ]]; then
        check_item ok "chip" "Apple Silicon ($arch)"
    else
        check_item fail "chip" "$arch; the e2e suite needs Apple Silicon"
    fi

    version=$(sw_vers -productVersion 2>/dev/null || echo "0")
    if (( ${version%%.*} >= 26 )); then
        check_item ok "macOS" "$version"
    elif (( ${version%%.*} >= 15 )); then
        check_item warn "macOS" "$version; Xcode 26 and newer need macOS 26 or later"
    else
        check_item fail "macOS" "$version; needs macOS 15 or later, and macOS 26 for Xcode 26"
    fi

    case "$(xcode_state)" in
        xcode)
            local xcode_version xcode_path
            xcode_path=$(xcode-select -p)
            xcode_version=$(xcodebuild -version 2>/dev/null | awk 'NR == 1 { print $2 }')
            if [[ -n $xcode_version ]] && (( ${xcode_version%%.*} >= 26 )); then
                check_item ok "Xcode" "Xcode $xcode_version at $xcode_path"
            else
                check_item fail "Xcode" "Xcode ${xcode_version:-unknown} at $xcode_path; the suite needs Xcode 26 or later"
            fi
            ;;
        clt)
            check_item fail "Xcode" "Command Line Tools only; install full Xcode 26, then: sudo xcode-select -s /Applications/Xcode.app"
            ;;
        *)
            check_item fail "Xcode" "no developer directory; install Xcode 26"
            ;;
    esac

    local avail_kb avail_gb
    avail_kb=$(df -k /System/Volumes/Data 2>/dev/null | awk 'NR == 2 { print $4 }')
    avail_gb=$(( ${avail_kb:-0} / 1048576 ))
    if (( avail_gb >= 200 )); then
        check_item ok "free disk" "${avail_gb} GB"
    elif (( avail_gb >= 50 )); then
        check_item warn "free disk" "${avail_gb} GB; forge and runner images add up, use 200 GB or more"
    else
        check_item fail "free disk" "${avail_gb} GB; needs at least 50 GB"
    fi

    local lan
    lan=$(lan_address)
    if [[ -z $lan ]]; then
        check_item warn "LAN address" "none found; forge containers cannot reach a host with no LAN address"
    else
        check_item ok "LAN address" "$lan"
    fi

    local cpu_count memory_gb
    cpu_count=$(sysctl -n hw.ncpu 2>/dev/null || echo 0)
    memory_gb=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 ))
    check_item ok "resources" "$cpu_count CPUs, $memory_gb GB memory"

    if command -v docker >/dev/null 2>&1; then
        if docker info >/dev/null 2>&1; then
            check_item ok "Docker" "$(docker info --format '{{.ServerVersion}}' 2>/dev/null)"
        else
            check_item warn "Docker" "installed but not running; the Docker lanes are skipped without it"
        fi
    else
        check_item warn "Docker" "not installed; the Docker lanes are skipped"
    fi

    if command -v container >/dev/null 2>&1; then
        if container system status >/dev/null 2>&1; then
            check_item ok "Apple container" "$(container --version 2>/dev/null | head -1)"
        else
            check_item warn "Apple container" "$(container --version 2>/dev/null | head -1); system not running (container system start)"
        fi
    else
        check_item warn "Apple container" "not installed; the Apple container lanes are skipped"
    fi

    if command -v tart >/dev/null 2>&1; then
        check_item ok "Tart" "$(tart --version 2>/dev/null)"
    else
        check_item warn "Tart" "not installed; the Tart lanes are skipped"
    fi

    case "$(gh_admin)" in
        yes)
            check_item ok "gh admin" "can read and change this repository's runners"
            ;;
        no)
            check_item warn "gh admin" "not a repository admin; that is fine in the runner account (mint a token with '$0 token' instead)"
            ;;
        unknown)
            check_item warn "gh admin" "cannot tell: gh is missing or not logged in (gh auth login)"
            ;;
    esac

    local group
    group=$(runner_group_state)
    case "$group" in
        ok)
            check_item ok "runner group" "no runner group allows every repository"
            ;;
        public:*)
            check_item warn "runner group" "allows every repository (${group#public:}); limit it to this repository in Settings > Actions > Runner groups"
            ;;
        *)
            check_item warn "runner group" "cannot read it (needs organization admin); confirm in Settings > Actions > Runner groups that the runner's group allows only this repository"
            ;;
    esac

    local runners
    if ! runners=$(registered_runner "$labels"); then
        check_item warn "runner label" "cannot read the runner list of $repo (see the message above)"
    elif [[ -z $runners ]]; then
        check_item warn "runner label" "no runner with the labels '$labels' yet; run create-user, prepare and register"
    else
        while IFS='|' read -r name status runner_labels; do
            [[ -n $name ]] || continue
            local level=warn
            [[ $status == online ]] && level=ok
            check_item "$level" "runner" "$name is $status ($runner_labels)"
        done <<< "$runners"
    fi

    local first_macos_vms
    first_macos_vms=$(count_running_tart_vms)
    if (( first_macos_vms >= macos_vm_cap )); then
        check_item warn "running VMs" "$first_macos_vms running; Apple allows $macos_vm_cap macOS VMs, so a Tart macOS lane refuses to start"
    else
        check_item ok "running VMs" "$first_macos_vms"
    fi

    local kinhin_containers
    kinhin_containers=$(count_containers 'kinhin-')
    if (( kinhin_containers > 0 )); then
        check_item warn "own kinhin workloads" "$kinhin_containers container(s) named kinhin-*; the suite leaves them alone, but it shares this Mac's CPU, memory and disk"
    else
        check_item ok "own kinhin workloads" "none"
    fi

    printf '\n'
    if (( report_problems > 0 )); then
        say "$report_problems check(s) failed; fix the rows marked fail before registering"
        return 1
    fi
    say 'no failing checks; register is the next step once prepare has run in the runner account'
    return 0
}

# --- create-user ---------------------------------------------------------------------------------

cmd_create_user() {
    [[ $user =~ ^[a-z][a-z0-9_-]*$ ]] || die "--user must be a short lowercase account name"
    [[ $(id -un) != "$user" ]] || die "run this from your admin account, not as $user"

    if id -u "$user" >/dev/null 2>&1; then
        say "user $user already exists; nothing to create"
        return 0
    fi

    say "will create the standard user '$user' with the home folder /Users/$user"
    say "it is not an administrator, has no automatic login, and shares this Mac's CPU, memory and disk"
    confirm "Create the user $user now?" || die "stopped"

    # sysadminctl asks for the new account's password (twice) and for admin rights through sudo.
    run sudo sysadminctl -addUser "$user" -fullName "kinhin e2e" -password - -home "/Users/$user"
    if (( ! dry )); then
        say "created $user"
    fi
    say "next: log in as $user once (System Settings → Users & Groups → switch user), open Terminal there,"
    say "and run: $0 prepare"
}

# --- prepare -------------------------------------------------------------------------------------

cmd_prepare() {
    say "preparing this account as the e2e runner ($(id -un))"

    case "$(xcode_state)" in
        xcode) say "Xcode: $(xcodebuild -version 2>/dev/null | head -1)" ;;
        clt)
            warn "only the Command Line Tools are selected; the suite needs full Xcode 26"
            say "fix it once with: sudo xcode-select -s /Applications/Xcode.app"
            ;;
        *)
            warn "no developer directory; install Xcode 26 before a run (this script does not install it)"
            ;;
    esac

    command -v brew >/dev/null 2>&1 || die "brew not found; install Homebrew from https://brew.sh as this user first"

    brew_install jq
    run brew tap openai/tools
    run brew trust openai/tools
    brew_install openai/tools/tart tart

    if (( want_docker )); then
        if docker info >/dev/null 2>&1; then
            say "Docker: $(docker info --format '{{.ServerVersion}}')"
        else
            if [[ ! -d /Applications/Docker.app ]]; then
                run brew install --cask docker
            fi
            run open -a Docker
            wait_for "Docker" 300 docker info \
                || die "Docker did not come up; start Docker Desktop once by hand (it needs the GUI) and rerun prepare"
        fi
    else
        say "--no-docker: leaving Docker alone; only the Apple container and Tart lanes can run"
    fi

    if command -v container >/dev/null 2>&1; then
        if container system status >/dev/null 2>&1; then
            say "Apple container system already running"
        else
            run container system start
            wait_for "Apple container system" 120 container system status || warn "Apple container system did not start"
        fi
    else
        warn "the container CLI is missing; install Apple's container tool, or run without its lanes"
    fi

    if (( pull_tart_bases )); then
        say "pulling the two Tart base images (tens of GB)"
        run tart pull ghcr.io/cirruslabs/macos-tahoe-base:latest
        run tart pull ghcr.io/cirruslabs/ubuntu:latest
    else
        say "Tart base images not pulled; add --pull-tart-bases for the Tart lanes (the suite clones them itself otherwise)"
    fi

    say "done; next: $0 register"
}

# --- register ------------------------------------------------------------------------------------

# runner_release_tag: the latest actions/runner tag, from gh when it works, else the public API (no login needed).
runner_release_tag() {
    local tag=""
    if command -v gh >/dev/null 2>&1; then
        tag=$(gh api repos/actions/runner/releases/latest --jq .tag_name 2>/dev/null) || tag=""
    fi
    if [[ -z $tag ]] && command -v jq >/dev/null 2>&1; then
        tag=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest 2>/dev/null | jq -r '.tag_name // ""') \
            || tag=""
    fi
    printf '%s' "$tag"
}

# install_service: install and start the login item. svc.sh reads its templates from the current directory.
install_service() {
    [[ -x $runner_home/svc.sh ]] || die "$runner_home has no svc.sh; delete that folder and run register again"
    if ! (cd "$runner_home" && ./svc.sh install); then
        die "svc.sh install failed: it needs a GUI login of $(id -un) (Terminal on this Mac, not ssh). Check with: launchctl print gui/$(id -u)"
    fi
    if ! (cd "$runner_home" && ./svc.sh start); then
        die "svc.sh start failed; check with: launchctl print gui/$(id -u) | grep actions.runner, and see $runner_home/_diag"
    fi
    return 0
}

cmd_register() {
    command -v curl >/dev/null 2>&1 || die "curl not found"

    local existing
    if existing=$(registered_runner "$labels" 2>/dev/null); then
        if [[ -n $existing ]]; then
            warn "a runner with the labels '$labels' is already registered:"
            printf '%s\n' "$existing" >&2
            say "run 'status', or 'unregister' first if this is a stale entry"
        fi
    else
        warn "cannot read the runner list of $repo; continuing without that check"
    fi

    say "will install the GitHub Actions runner in $runner_home, named '$runner_name' with labels '$labels'"
    say "it starts at login and runs one job at a time on this Mac"
    confirm "Register and start the runner now?" || die "stopped"

    # config.sh refuses to configure a folder that is already configured, so finish the login item instead.
    if (( ! dry )); then
        local configured
        configured=$(runner_configured)
        if [[ -n $configured && $configured != "$runner_name" ]]; then
            die "$runner_home is configured as '$configured', not '$runner_name'; run unregister first, or delete that folder and register again"
        fi
        if [[ -n $configured ]]; then
            say "'$configured' is already configured in $runner_home; skipping the download and config.sh"
            install_service
            say "registered; next: scripts/e2e-mac-setup.sh status, then verify --tier quick from your admin account"
            return 0
        fi
    fi

    local tag url archive
    if (( dry )); then
        say "[dry-run] gh api repos/actions/runner/releases/latest --jq .tag_name"
        tag="<latest-tag>"
    else
        tag=$(runner_release_tag)
        [[ -n $tag ]] || die "cannot read the latest Actions runner release; check the network and https://github.com/actions/runner/releases"
    fi
    url="https://github.com/actions/runner/releases/download/$tag/actions-runner-osx-arm64-${tag#v}.tar.gz"

    if (( dry )); then
        say "[dry-run] mkdir -p $runner_home"
        say "[dry-run] curl -fsSL $url -o /tmp/actions-runner.tar.gz"
        say "[dry-run] tar xzf /tmp/actions-runner.tar.gz -C $runner_home"
        if (( token_stdin )); then
            say "[dry-run] read the registration token from stdin (not printed)"
        else
            say "[dry-run] gh api -X POST repos/$repo/actions/runners/registration-token --jq .token  (not printed)"
        fi
        say "[dry-run] cd $runner_home && ./config.sh --unattended --replace --name $runner_name --labels $labels --work _work --url https://github.com/$repo --token <token>"
        say "[dry-run] cd $runner_home && ./svc.sh install && ./svc.sh start"
        return 0
    fi

    mkdir -p "$runner_home"
    archive="$(mktemp -t actions-runner).tar.gz"
    say "downloading $url"
    curl -fsSL "$url" -o "$archive" || { rm -f "$archive"; die "cannot download $url (release $tag); check the network and the release at https://github.com/actions/runner/releases"; }
    [[ -s $archive ]] || { rm -f "$archive"; die "the download is empty: $url"; }
    tar xzf "$archive" -C "$runner_home" || { rm -f "$archive"; die "the download is not a runner archive: $url"; }
    rm -f "$archive"
    [[ -x $runner_home/config.sh ]] \
        || die "the archive unpacked without config.sh in $runner_home; delete that folder and run register again"

    # The registration token lives for one hour. It reaches config.sh as an argument (visible to ps for that
    # moment) and is never printed, written to disk or exported beyond this function.
    local token
    if (( token_stdin )); then
        token=$(read_token) || die "no registration token on stdin; run '$0 token' in an admin account and pipe it in"
    else
        case "$(gh_admin)" in
            yes)
                warn "minting the token from this account's gh login; a runner account should not keep one (use --token-stdin)"
                token=$(gh api -X POST "repos/$repo/actions/runners/registration-token" --jq .token) \
                    || die "cannot mint a registration token; the account needs admin on $repo"
                ;;
            *)
                die "no repository admin gh login here; run '$0 token' in an admin account and pipe it in: $0 register --token-stdin"
                ;;
        esac
    fi

    if ! (cd "$runner_home" && ./config.sh --unattended --replace \
        --name "$runner_name" --labels "$labels" --work _work \
        --url "https://github.com/$repo" --token "$token"); then
        unset token
        die "config.sh failed; read its message above (the name is replaced on GitHub, not in this folder)"
    fi
    unset token

    install_service

    say "registered; next: scripts/e2e-mac-setup.sh status, then verify --tier quick from your admin account"
}

# --- token ---------------------------------------------------------------------------------------

# cmd_token: print one short-lived token on stdout, for `register --token-stdin` or `unregister --token-stdin`.
cmd_token() {
    (( dry )) && die "--dry-run cannot mint a token; this command only prints one"
    case "$(gh_admin)" in
        yes) ;;
        no) die "this account's gh is not a repository admin; a runner token needs admin" ;;
        *) die "gh is missing or not logged in; run 'gh auth login' in an admin account first" ;;
    esac
    local kind=registration-token
    (( token_remove )) && kind=remove-token
    gh api -X POST "repos/$repo/actions/runners/$kind" --jq .token \
        || die "cannot mint a $kind; the account needs admin on $repo"
}

# --- status --------------------------------------------------------------------------------------

cmd_status() {
    say "runner state for $repo (labels $labels)"
    local runners
    if ! runners=$(registered_runner "$labels"); then
        say "cannot read the runner list of $repo; the runner state is unknown"
    elif [[ -z $runners ]]; then
        say "no runner with the labels '$labels' is registered"
    else
        while IFS='|' read -r name status runner_labels; do
            [[ -n $name ]] || continue
            say "$name: $status ($runner_labels)"
        done <<< "$runners"
    fi
    if (( dry )); then
        return 0
    fi

    if pgrep -f "actions-runner-e2e/.*Runner.Listener" >/dev/null 2>&1; then
        say "local listener process: running"
    else
        say "local listener process: not running in this account"
    fi

    say "this account: $(id -un), VMs running: $(count_running_tart_vms), kinhin containers: $(count_containers 'kinhin-')"

    command -v gh >/dev/null 2>&1 || return 0
    say "recent e2e runs"
    gh run list --repo "$repo" --workflow e2e.yml --limit 5 2>/dev/null || say "no e2e runs yet"
    return 0
}

# --- unregister ----------------------------------------------------------------------------------

cmd_unregister() {
    if [[ ! -d $runner_home ]] && (( ! dry )); then
        die "$runner_home not found; run this as the account that ran register"
    fi
    say "will stop the runner, remove its login item, and delete '$runner_name' from $repo on GitHub"
    confirm "Unregister the runner now?" || die "stopped"

    if (( dry )); then
        say "[dry-run] cd $runner_home && ./svc.sh stop && ./svc.sh uninstall"
        if (( token_stdin )); then
            say "[dry-run] read the removal token from stdin (not printed)"
        else
            say "[dry-run] gh api -X POST repos/$repo/actions/runners/remove-token --jq .token  (not printed)"
        fi
        say "[dry-run] cd $runner_home && ./config.sh remove --token <token>"
        return 0
    fi

    (cd "$runner_home" && ./svc.sh stop) >/dev/null 2>&1 || true
    (cd "$runner_home" && ./svc.sh uninstall) \
        || warn "svc.sh uninstall failed; stop the login item by hand (launchctl print gui/$(id -u))"

    local token
    if (( token_stdin )); then
        token=$(read_token) || die "no removal token on stdin; run '$0 token --remove' in an admin account and pipe it in"
    else
        case "$(gh_admin)" in
            yes)
                token=$(gh api -X POST "repos/$repo/actions/runners/remove-token" --jq .token) \
                    || die "cannot mint a removal token"
                ;;
            *)
                die "no repository admin gh login here; run '$0 token --remove' in an admin account and pipe it in: $0 unregister --token-stdin"
                ;;
        esac
    fi

    if ! (cd "$runner_home" && ./config.sh remove --token "$token"); then
        unset token
        local remaining
        if ! remaining=$(registered_runner "$labels" 2>/dev/null); then
            die "config.sh remove failed and the runner list cannot be read; check Settings → Actions → Runners"
        fi
        [[ -z $remaining ]] || die "config.sh remove failed and the runner is still on GitHub; remove it in Settings → Actions → Runners"
        warn "the runner was already gone from GitHub; only the local files are left"
    fi
    unset token
    say "removed; the runner files stay in $runner_home (delete the folder to reclaim the space)"
}

# --- verify --------------------------------------------------------------------------------------

cmd_verify() {
    local runners
    if ! runners=$(registered_runner "$labels"); then
        (( dry )) && warn "cannot read the runner list of $repo; a real dispatch needs gh here"
        (( dry )) || die "cannot read the runner list of $repo; check gh auth and the network"
    elif [[ -z $runners ]]; then
        (( dry )) && warn "no runner with the labels '$labels' is registered; a real dispatch needs register first"
        (( dry )) || die "no runner with the labels '$labels'; run register first"
    fi

    say "dispatching e2e.yml with tier=$tier on the self-hosted kinhin-e2e runner"
    say "this runs the checked-out code on this Mac, in containers and VMs"
    say "the quick tier needs no Docker; the local tier boots Gitea, Forgejo and the runtimes"
    confirm "Dispatch the workflow now?" || die "stopped"

    if (( dry )); then
        say "[dry-run] gh workflow run e2e.yml --repo $repo -f tier=$tier"
        say "[dry-run] gh run watch --repo $repo <new run id> --exit-status"
        return 0
    fi

    command -v gh >/dev/null 2>&1 || die "gh not found"
    # Remember the newest run first, so the poll below cannot mistake an older run for this dispatch.
    local previous
    previous=$(gh run list --repo "$repo" --workflow e2e.yml --limit 1 --json databaseId --jq '.[0].databaseId // ""' 2>/dev/null || true)
    gh workflow run e2e.yml --repo "$repo" -f tier="$tier" || die "cannot dispatch e2e.yml"

    local run_id i=0 new_ids
    while true; do
        sleep 3
        i=$((i + 3))
        # Take the lowest id newer than the one before the dispatch: a concurrent dispatch gets a higher id.
        new_ids=$(gh run list --repo "$repo" --workflow e2e.yml --limit 20 --json databaseId \
            --jq '.[].databaseId' 2>/dev/null | awk -v prev="${previous:-0}" '$1 > prev' | sort -n || true)
        run_id=$(printf '%s\n' "$new_ids" | sed -n '1p')
        if [[ -n $run_id ]]; then
            [[ $(printf '%s\n' "$new_ids" | wc -l) -lt 2 ]] \
                || warn "another dispatch started at the same time; watching run $run_id"
            break
        fi
        (( i < 60 )) || die "the run did not appear; check 'gh run list --repo $repo --workflow e2e.yml'"
    done

    say "watching run $run_id"
    gh run watch --repo "$repo" "$run_id" --exit-status || die "the run failed; read it with: gh run view --repo $repo $run_id --log-failed"
    say "the run passed"
}

# --- dispatch ------------------------------------------------------------------------------------

case "$command" in
    check) cmd_check ;;
    create-user) cmd_create_user ;;
    prepare) cmd_prepare ;;
    register) cmd_register ;;
    status) cmd_status ;;
    token) cmd_token ;;
    unregister) cmd_unregister ;;
    verify) cmd_verify ;;
    *) usage ;;
esac
