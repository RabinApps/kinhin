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
