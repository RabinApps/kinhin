set -euo pipefail
# prerequisites (minimal base images lack them)
need=""
command -v git >/dev/null 2>&1 || need="$need git"
command -v jq >/dev/null 2>&1 || need="$need jq"
command -v sudo >/dev/null 2>&1 || need="$need sudo"
command -v unzip >/dev/null 2>&1 || need="$need unzip"
command -v zsh >/dev/null 2>&1 || need="$need zsh"
command -v rsync >/dev/null 2>&1 || need="$need rsync"
dpkg-query -W -f='${Status}' libatomic1 2>/dev/null | grep -q 'ok installed' || need="$need libatomic1"
[ -e /etc/ssl/certs/ca-certificates.crt ] || need="$need ca-certificates"
if [ -n "$need" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y --no-install-recommends $need
fi