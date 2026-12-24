set -euo pipefail
# prerequisites (minimal base images lack them)
need=""
command -v curl >/dev/null 2>&1 || need="$need curl"
command -v git >/dev/null 2>&1 || need="$need git"
[ -e /etc/ssl/certs/ca-certificates.crt ] || need="$need ca-certificates"
if [ -n "$need" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y --no-install-recommends $need
fi
if [ ! -x /opt/gitea-runner/gitea-runner ] || [ ! -f '/opt/gitea-runner/.kinhin-nodump-v3.5.0' ]; then
  mkdir -p /opt/gitea-runner
  cd /opt/gitea-runner
  rm -f gitea-runner .kinhin-nodump-v*
  kinhin_cache=/var/kinhin-cache/gitea-runner-build
  kinhin_temporary=""
  if ! mkdir -p "$kinhin_cache" 2>/dev/null || [ ! -w "$kinhin_cache" ]; then
    kinhin_cache="$(mktemp -d)"
    kinhin_temporary="$kinhin_cache"
  fi
  kinhin_go="$kinhin_cache/go-1.27.5-arm64"
  if [ ! -x "$kinhin_go/bin/go" ]; then
    curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://dl.google.com/go/go1.27.5.linux-arm64.tar.gz' -o 'go.tar.gz'
    expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://dl.google.com/go/go1.27.5.linux-arm64.tar.gz.sha256' || true)"
    if [ -z "$expected" ]; then
      echo "error: could not determine the published SHA-256 for go.tar.gz; refusing to install" >&2
      rm -f 'go.tar.gz'
      exit 1
    fi
    if command -v sha256sum >/dev/null 2>&1; then
      actual="$(sha256sum 'go.tar.gz' | cut -d' ' -f1)"
    else
      actual="$(shasum -a 256 'go.tar.gz' | cut -d' ' -f1)"
    fi
    if [ "$actual" != "$expected" ]; then
      echo "error: SHA-256 mismatch for go.tar.gz (expected $expected, got $actual)" >&2
      rm -f 'go.tar.gz'
      exit 1
    fi
    rm -rf "$kinhin_go"
    mkdir -p "$kinhin_go"
    tar xzf go.tar.gz -C "$kinhin_go" --strip-components 1
    rm go.tar.gz
  fi
  kinhin_src="$(mktemp -d)"
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch 'v3.5.0' \
    https://gitea.com/gitea/runner.git "$kinhin_src"
  if [ "$(git -C "$kinhin_src" rev-parse HEAD)" != '699a97fc8cbd58e1381717710a7431aac70893a3' ]; then
    echo "error: gitea-runner v3.5.0 is not at commit 699a97fc8cbd58e1381717710a7431aac70893a3; refusing to build it" >&2
    exit 1
  fi
  cat > "$kinhin_src/kinhin_nodump_linux.go" <<'KINHIN_GO'
//go:build linux

package main

import "golang.org/x/sys/unix"

// Added by kinhin: a job of this runner runs as the same user, without CAP_SYS_PTRACE, and must not read the
// runner's memory, where its credential is.
func init() {
	if err := unix.Prctl(unix.PR_SET_DUMPABLE, 0, 0, 0, 0); err != nil {
		panic("kinhin: cannot make gitea-runner non-dumpable: " + err.Error())
	}
}
KINHIN_GO
  (cd "$kinhin_src" && GOTOOLCHAIN=auto GOFLAGS=-mod=readonly CGO_ENABLED=0 \
    GOPATH="$kinhin_cache/gopath" GOMODCACHE="$kinhin_cache/mod" GOCACHE="$kinhin_cache/build" \
    "$kinhin_go/bin/go" build -trimpath -ldflags '-s -w -X gitea.com/gitea/runner/internal/pkg/ver.version=v3.5.0' -o /opt/gitea-runner/gitea-runner .)
  rm -rf "$kinhin_src"
  if [ -n "$kinhin_temporary" ]; then
    chmod -R u+w "$kinhin_temporary"
    rm -rf "$kinhin_temporary"
  fi
  /opt/gitea-runner/gitea-runner --version
  touch '/opt/gitea-runner/.kinhin-nodump-v3.5.0'
fi
echo "linux gitea-runner v3.5.0 installed (built by kinhin, non-dumpable)"