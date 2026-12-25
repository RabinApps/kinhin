export DEBIAN_FRONTEND=noninteractive
pick() { for n in "$@"; do if apt-cache show "$n" >/dev/null 2>&1; then echo "$n"; return; fi; done; echo "$1"; }
if ! dpkg-query -W -f='${Status}' __FIRST__ 2>/dev/null | grep -q 'install ok installed'; then
  __SUDO__apt-get update -qq
  __SUDO__apt-get install -y --no-install-recommends __PACKAGES__
fi
