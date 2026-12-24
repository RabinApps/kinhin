# Docker Hub cache (container.docker): dockerd pulls through kinhin's registry cache.
if mkdir -p /etc/docker && cat > /etc/docker/daemon.json.kinhin-new <<'KINHIN_DAEMON_JSON'
{
  "registry-mirrors" : [
    "http://192.168.64.1:5000"
  ]
}
KINHIN_DAEMON_JSON
then
  mv -f /etc/docker/daemon.json.kinhin-new /etc/docker/daemon.json && kinhin_daemon_json_written=1
fi
if [ -z "${kinhin_daemon_json_written:-}" ]; then
  rm -rf /etc/docker/daemon.json.kinhin-new 2>/dev/null
  echo "kinhin: warning: could not write /etc/docker/daemon.json; dockerd pulls straight from Docker Hub" >&2
fi

# Docker inside this runner container (container.docker): start dockerd before the runner registers.
if ! docker info >/dev/null 2>&1; then
  if ! command -v dockerd >/dev/null 2>&1 || ! command -v docker >/dev/null 2>&1; then
    echo "kinhin: container.docker is on but the image has no dockerd; rebuild it with kinhin image prepare --container" >&2
    exit 1
  fi
  # dockerd writes /proc/sys/net/ipv4/ip_forward; /proc/sys is mounted read-only.
  if ! mount -o remount,rw /proc/sys 2>/dev/null && [ ! -w /proc/sys/net/ipv4/ip_forward ]; then
    echo "kinhin: warning: could not remount /proc/sys read-write; dockerd may fail to start" >&2
  fi
  # A pid file left by a daemon that stopped with the container makes dockerd refuse to start.
  if [ -f /var/run/docker.pid ] && ! kill -0 "$(cat /var/run/docker.pid 2>/dev/null)" 2>/dev/null; then
    rm -f /var/run/docker.pid
  fi
  setsid nohup dockerd >/var/log/dockerd.log 2>&1 < /dev/null &
  docker_ready=""
  for _ in $(seq 1 60); do
    if docker info >/dev/null 2>&1; then
      docker_ready=1
      break
    fi
    sleep 1
  done
  if [ -z "$docker_ready" ]; then
    echo "kinhin: dockerd did not start within 60 s; the end of /var/log/dockerd.log:" >&2
    tail -n 10 /var/log/dockerd.log >&2
    exit 1
  fi
  echo "dockerd started"
fi

# Docker build cache (docker: { build_cache: true }): /var/lib/docker is kept between jobs. Images and the build
# cache stay; containers, networks and volumes the last job left behind do not.
leftover_containers="$(docker ps -aq 2>/dev/null)"
if [ -n "$leftover_containers" ]; then
  docker rm -f $leftover_containers >/dev/null 2>&1 \
    || echo "kinhin: warning: could not remove the containers an earlier job left in dockerd" >&2
fi
docker network prune -f >/dev/null 2>&1 || true
docker volume ls -q 2>/dev/null | grep -v '^buildx_buildkit_' | xargs -r docker volume rm -f >/dev/null 2>&1 || true
docker_state_used="$(df --output=pcent /var/lib/docker 2>/dev/null | tail -n 1 | tr -dc '0-9')"
if [ -n "$docker_state_used" ] && [ "$docker_state_used" -ge 80 ]; then
  echo "kinhin: the Docker build cache volume is ${docker_state_used}% full; pruning unused images and build cache" >&2
  docker system prune -af >/dev/null 2>&1 || true
fi
echo "Docker build cache: $(df -h --output=used /var/lib/docker 2>/dev/null | tail -n 1 | tr -d ' ') in /var/lib/docker"

# Docker under Rosetta (container.platform: linux/amd64): builds go through a docker-container builder,
# since dockerd's built-in BuildKit cannot start RUN steps under Rosetta.
buildx_version="$(docker buildx version 2>/dev/null | awk '{print $2}' | sed 's/^v//')"
if [ -z "$buildx_version" ] \
  || [ "$(printf '%s\n' 0.14.0 "$buildx_version" | sort -V | head -n 1)" != "0.14.0" ]; then
  echo "kinhin: warning: docker build fails under Rosetta on this runner: kinhin's builder needs buildx" \
    "0.14.0 or later (found ${buildx_version:-none}); install docker-buildx in the image" >&2
elif docker buildx inspect kinhin 2>/dev/null | grep -q '^Driver: *docker-container$' \
  || { docker buildx rm kinhin >/dev/null 2>&1
       docker buildx create --name kinhin --driver docker-container --driver-opt default-load=true >/dev/null; }; then
  for runner_dir in /opt/actions-runner /opt/actions-runner-*; do
    [ -d "$runner_dir" ] || continue
    grep -qs '^BUILDX_BUILDER=' "$runner_dir/.env" || echo 'BUILDX_BUILDER=kinhin' >> "$runner_dir/.env"
  done
  echo 'export BUILDX_BUILDER=kinhin' > /etc/profile.d/kinhin-buildx.sh
  { docker context inspect kinhin >/dev/null 2>&1 \
      || docker context create kinhin --description "local dockerd; builds via the kinhin buildx builder" \
           --docker host=unix:///var/run/docker.sock >/dev/null 2>&1; } \
    && docker context use kinhin >/dev/null 2>&1 \
    || echo "kinhin: warning: could not make kinhin the current Docker context; builds need BUILDX_BUILDER" >&2
  echo "docker build uses the kinhin buildx builder"
else
  echo "kinhin: warning: could not create the kinhin buildx builder; docker build fails under Rosetta" >&2
fi

set -euo pipefail
# A daemon left from an earlier registration would keep running beside the new one.
stop_signal() {
  kill "$1" 2>/dev/null && return 0
  [ "$(id -u)" -ne 0 ] || return 1
  sudo -n kill "$1" 2>/dev/null
}
stop_agent() {
  [ -d /proc/self ] || return 0
  wanted="$1"
  shift
  wanted_args="$*"
  for attempt in 1 2 3 4 5 6; do
    found=""
    for dir in /proc/[0-9]*; do
      pid="${dir#/proc/}"
      [ "$pid" != "$$" ] || continue
      line=$(tr '\0' ' ' < "$dir/cmdline" 2>/dev/null) || continue
      first="${line%% *}"
      [ "${first##*/}" = "$wanted" ] || continue
      rest="${line#"$first"}"
      if [ -n "$wanted_args" ]; then
        case "$rest" in
          " $wanted_args"|" $wanted_args "*) ;;
          *) continue ;;
        esac
      fi
      found=1
      stop_signal "$pid" || true
    done
    [ -n "$found" ] || return 0
    # The sixth pass is a last scan after the fifth wait, so an agent that exits in it is not reported.
    [ "$attempt" = 6 ] || sleep 1
  done
  echo "an earlier $wanted $wanted_args is still running" >&2
  return 1
}
stop_agent 'gitea-runner' 'daemon'

# Gitea/Forgejo runner 1 of 1
mkdir -p "/opt/gitea-runner/run-1"
cd "/opt/gitea-runner/run-1"
rm -f .runner
(umask 077; printf '%s' 'REGTOKEN' > .kinhin-token)
"/opt/gitea-runner/gitea-runner" register --no-interactive \
    --instance 'https://gitea.example.com' \
    --token-file .kinhin-token \
    --labels 'kinhin-linux,ubuntu:docker://node:20' \
    --name 'kinhin-1' >/dev/null
rm -f .kinhin-token
# Keep a copy of each task's log in joblogs/ as the job runs: the Gitea API has no log, and kinhin
# streams these files into the pipeline view.
mkdir -p joblogs
printf 'log:\n  job:\n    dir: "%s/joblogs"\n' "$PWD" > config.yaml
nohup "/opt/gitea-runner/gitea-runner" daemon --config config.yaml > daemon.log 2>&1 < /dev/null &
