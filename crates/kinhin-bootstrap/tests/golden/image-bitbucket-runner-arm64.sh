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
mkdir -p /opt/bitbucket-runner
cd /opt/bitbucket-runner
if [ ! -x /opt/bitbucket-runner/bin/start.sh ]; then
  curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://product-downloads.atlassian.com/software/bitbucket/pipelines/atlassian-bitbucket-pipelines-runner-6.0.8.tar.gz' -o 'runner.tar.gz'
  expected="$(echo '2628a0787492fe3bd9ca7d3d26a32c11dfc92f3c28c8270381e7c4726e2edd26' || true)"
  if [ -z "$expected" ]; then
    echo "error: could not determine the published SHA-256 for runner.tar.gz; refusing to install" >&2
    rm -f 'runner.tar.gz'
    exit 1
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum 'runner.tar.gz' | cut -d' ' -f1)"
  else
    actual="$(shasum -a 256 'runner.tar.gz' | cut -d' ' -f1)"
  fi
  if [ "$actual" != "$expected" ]; then
    echo "error: SHA-256 mismatch for runner.tar.gz (expected $expected, got $actual)" >&2
    rm -f 'runner.tar.gz'
    exit 1
  fi
  tar xzf runner.tar.gz
  rm runner.tar.gz
fi
if [ ! -x /opt/bitbucket-runner/jdk/bin/java ]; then
  curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/adoptium/temurin25-binaries/releases/download/jdk-25.0.4.1+1/OpenJDK25U-jdk_aarch64_linux_hotspot_25.0.4.1_1.tar.gz' -o 'jdk.tar.gz'
  expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/adoptium/temurin25-binaries/releases/download/jdk-25.0.4.1+1/OpenJDK25U-jdk_aarch64_linux_hotspot_25.0.4.1_1.tar.gz.sha256.txt' | awk '{print $1}' | head -1 || true)"
  if [ -z "$expected" ]; then
    echo "error: could not determine the published SHA-256 for jdk.tar.gz; refusing to install" >&2
    rm -f 'jdk.tar.gz'
    exit 1
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum 'jdk.tar.gz' | cut -d' ' -f1)"
  else
    actual="$(shasum -a 256 'jdk.tar.gz' | cut -d' ' -f1)"
  fi
  if [ "$actual" != "$expected" ]; then
    echo "error: SHA-256 mismatch for jdk.tar.gz (expected $expected, got $actual)" >&2
    rm -f 'jdk.tar.gz'
    exit 1
  fi
  mkdir -p jdk
  tar xzf jdk.tar.gz -C jdk --strip-components 1
  rm jdk.tar.gz
fi
cat > runner.sh <<'LAUNCH'
#!/bin/bash
set -euo pipefail
JDK=/opt/bitbucket-runner/jdk
if [ -d "$JDK/Contents/Home" ]; then JDK="$JDK/Contents/Home"; fi
export JAVA_HOME="$JDK"
export PATH="$JDK/bin:$PATH"
cd /opt/bitbucket-runner/bin
exec ./start.sh "$@"
LAUNCH
chmod +x runner.sh
echo "linux bitbucket runner v6.0.8 installed"