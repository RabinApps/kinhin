#!/bin/bash
# Bakes what a web project's CI jobs need from the operating system into a Linux container image:
# the PostgreSQL server and client, and the system libraries Playwright's Chromium, Firefox and WebKit need.
#
# Why bake instead of installing in the job: with `runners_per_vm` above 1, jobs run as a non-root runner
# user with no sudo, so a job-time `apt-get install` or `playwright install-deps` fails with "Permission denied".
# Playwright's browsers themselves still download at job time into the runner user's own cache; only the
# system libraries need root.
#
# Point `container.provision_script` (or a pool's `provision_script`) at this file, or run
# `kinhin image prepare --container --provision-script FILE`. It runs once, as root, in an Ubuntu 24.04 image
# after the runner agents install, and is safe to run again. Its package names are Ubuntu 24.04's (the `t64`
# library names and `libavif16`), so it refuses any other release before it installs anything.
# If you already have a provision script, copy the `apt-get install` list, `PLAYWRIGHT_VERSION` assignment and
# `npx ... install-deps` command into it: a pool takes one script.
# See docs/runner-images.md ("Image recipes") and docs/toolchains.md ("What a no-sudo Linux runner must have baked").
# kinhin runs this file as is and does not pass your shell's environment into the image.
set -euo pipefail

# Playwright release whose `install-deps` list of system packages is used. Ubuntu 24.04's apt Node is 18, which
# Playwright 1.55 still runs on (newer releases need Node 20+, so install a newer Node first to use one). The list
# changes little between releases, and projects on a newer Playwright keep working with it.
PLAYWRIGHT_VERSION=1.55.0
export DEBIAN_FRONTEND=noninteractive

# The final check names Ubuntu 24.04 packages, so fail here, before anything is installed, on any other release
# (Debian 12 has no t64 names and no libavif16) rather than after a bake that then cannot pass.
. /etc/os-release
if [ "${ID:-}" != ubuntu ] || [ "${VERSION_ID:-}" != 24.04 ]; then
  echo "provision-web-ci.sh needs Ubuntu 24.04; this image is ${PRETTY_NAME:-unknown}." >&2
  exit 1
fi

apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates curl unzip postgresql postgresql-client nodejs npm

# Playwright works out the right apt packages for this distribution (GTK 4, GStreamer, graphene, avif, fonts ...
# for WebKit; GTK 3 for Firefox) and installs them. Only the libraries: the browsers download at job time.
npx --yes "playwright@${PLAYWRIGHT_VERSION}" install-deps chromium firefox webkit
rm -rf /var/lib/apt/lists/* /root/.npm

# The package starts a cluster when it installs; an image should not carry one. Jobs start their own
# (scripts like `initdb -D "$tmp"` use the binaries under /usr/lib/postgresql/*/bin).
if command -v pg_lsclusters >/dev/null 2>&1; then
  pg_lsclusters --no-header | while read -r version name _; do
    pg_dropcluster --stop "$version" "$name"
  done
fi

# Output lands in `kinhin logs` as an audit trail, and a missing piece fails the bake instead of the first job.
psql --version
ls /usr/lib/postgresql/*/bin/initdb
unzip -v | head -n 1
dpkg-query -W libgtk-4-1 libgtk-3-0t64 libgraphene-1.0-0 libevent-2.1-7t64 libgstreamer-plugins-bad1.0-0 libavif16 gstreamer1.0-libav
