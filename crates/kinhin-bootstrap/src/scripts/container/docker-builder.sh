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
