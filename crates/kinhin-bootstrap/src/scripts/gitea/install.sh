set -euo pipefail
{{prerequisites}}
if [ ! -x /opt/gitea-runner/gitea-runner ] || [ ! -f '/opt/gitea-runner/.kinhin-nodump-v{{version}}' ]; then
  mkdir -p /opt/gitea-runner
  cd /opt/gitea-runner
  rm -f gitea-runner .kinhin-nodump-v*
  kinhin_cache=/var/kinhin-cache/gitea-runner-build
  kinhin_temporary=""
  if ! mkdir -p "$kinhin_cache" 2>/dev/null || [ ! -w "$kinhin_cache" ]; then
    kinhin_cache="$(mktemp -d)"
    kinhin_temporary="$kinhin_cache"
  fi
  kinhin_go="$kinhin_cache/go-{{go}}-{{arch}}"
  if [ ! -x "$kinhin_go/bin/go" ]; then
    {{download_go}}
    rm -rf "$kinhin_go"
    mkdir -p "$kinhin_go"
    tar xzf go.tar.gz -C "$kinhin_go" --strip-components 1
    rm go.tar.gz
  fi
  kinhin_src="$(mktemp -d)"
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch 'v{{version}}' \
    https://gitea.com/gitea/runner.git "$kinhin_src"
{{check_commit}}  cat > "$kinhin_src/kinhin_nodump_linux.go" <<'KINHIN_GO'
{{nodump_source}}KINHIN_GO
  (cd "$kinhin_src" && GOTOOLCHAIN=auto GOFLAGS=-mod=readonly CGO_ENABLED=0 \
    GOPATH="$kinhin_cache/gopath" GOMODCACHE="$kinhin_cache/mod" GOCACHE="$kinhin_cache/build" \
    "$kinhin_go/bin/go" build -trimpath -ldflags '-s -w -X gitea.com/gitea/runner/internal/pkg/ver.version=v{{version}}' -o /opt/gitea-runner/gitea-runner .)
  rm -rf "$kinhin_src"
  if [ -n "$kinhin_temporary" ]; then
    chmod -R u+w "$kinhin_temporary"
    rm -rf "$kinhin_temporary"
  fi
  /opt/gitea-runner/gitea-runner --version
  touch '/opt/gitea-runner/.kinhin-nodump-v{{version}}'
fi
echo "linux gitea-runner v{{version}} installed (built by kinhin, non-dumpable)"
