set -euo pipefail
# prerequisites (minimal base images lack them)
need=""
command -v curl >/dev/null 2>&1 || need="$need curl"
command -v git >/dev/null 2>&1 || need="$need git"
command -v xz >/dev/null 2>&1 || need="$need xz-utils"
[ -e /etc/ssl/certs/ca-certificates.crt ] || need="$need ca-certificates"
if [ -n "$need" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y --no-install-recommends $need
fi

# apt packages (guarded so re-runs no-op). "a|b" is one package by alternatives: the first name this
# release's apt knows (a library renamed between base images).
export DEBIAN_FRONTEND=noninteractive
for p in 'curl' 'git' 'unzip' 'xz-utils' 'zip' 'libglu1-mesa' 'clang' 'cmake' 'ninja-build' 'pkg-config' 'libgtk-3-dev' 'liblzma-dev'; do
  installed=""
  for name in ${p//|/ }; do
    if dpkg-query -W -f='${Status}' "$name" 2>/dev/null | grep -q 'install ok installed'; then installed=1; fi
  done
  if [ -z "$installed" ]; then
    apt-get update -qq
    pick="${p%%|*}"
    for name in ${p//|/ }; do
      if apt-cache show "$name" >/dev/null 2>&1; then pick="$name"; break; fi
    done
    apt-get install -y --no-install-recommends "$pick"
  fi
done
# Stack steps (version-pinned installs, e.g. flutter)
# Flutter SDK (git install into /opt/flutter; blobless clone keeps history + tags small). /opt is
# root's, so the directory is made and handed to the installing user first (a tart guest installs
# as its admin user through sudo; a container bake runs as root).
flutter_ref='stable'
if [ ! -x /opt/flutter/bin/flutter ]; then
  mkdir -p /opt/flutter && chown "$(id -u):$(id -g)" /opt/flutter
  git clone --filter=blob:none https://github.com/flutter/flutter.git /opt/flutter
fi
git -C /opt/flutter fetch --tags --force --quiet origin
if git -C /opt/flutter rev-parse --verify --quiet "origin/$flutter_ref" >/dev/null; then
  git -C /opt/flutter checkout --quiet -B "$flutter_ref" "origin/$flutter_ref"
else
  git -C /opt/flutter checkout --quiet "$flutter_ref"
fi
# PATH for this script and for every runner login shell
export PATH="/opt/flutter/bin:$PATH"
printf '%s\n' 'export PATH="/opt/flutter/bin:$PATH"' | tee /etc/profile.d/kinhin-flutter.sh >/dev/null
# fetch the Dart SDK plus web and Linux-desktop artifacts now, not during the first job
flutter config --no-analytics --no-cli-animations >/dev/null 2>&1 || true
flutter --version
flutter precache --universal --web --linux
# Audit trail: verify every managed tool (output is logged)
/opt/flutter/bin/flutter --version
