# Docker Hub cache (container.docker): dockerd pulls through kinhin's registry cache.
if mkdir -p /etc/docker && cat > /etc/docker/daemon.json.kinhin-new <<'KINHIN_DAEMON_JSON'
{{json}}
KINHIN_DAEMON_JSON
then
  mv -f /etc/docker/daemon.json.kinhin-new /etc/docker/daemon.json && kinhin_daemon_json_written=1
fi
if [ -z "${kinhin_daemon_json_written:-}" ]; then
  rm -rf /etc/docker/daemon.json.kinhin-new 2>/dev/null
  echo "kinhin: warning: could not write /etc/docker/daemon.json; dockerd pulls straight from Docker Hub" >&2
fi
