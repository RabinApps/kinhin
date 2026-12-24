#!/bin/bash
# Attacks the real sandbox for tasks on a Linux host (crates/kinhin-features/tests/sandbox_live), with decoys that it makes
# itself. Nothing of the machine is changed.
#
#   scripts/rust/sandbox-test.sh [test options]    such as `outlives` (only tests with that in their name)
#
#   KINHIN_SANDBOX_TOOLS   a folder with bwrap, socat, rg, node or srt, for those that are not installed. See "Sandboxed runs
#                          on Linux" in docs/tasks.md for what is needed
#   KINHIN_SANDBOX_USER    who runs the tests when this is started by root, which the sandbox refuses; default nobody
#
# It also needs python3, curl, pgrep and util-linux. An attack that does not work outside the sandbox either fails its test.
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(uname -s)" != Linux ]]; then
    echo "sandbox test: needs Linux" >&2
    exit 1
fi
for name in python3 curl pgrep unshare ipcrm; do
    if ! command -v "$name" >/dev/null 2>&1; then
        echo "sandbox test: $name is not installed" >&2
        exit 1
    fi
done

program="$(cargo test --locked --package kinhin-features --test sandbox_live --no-run --message-format=json |
    node -e '
        const lines = require("fs").readFileSync(0, "utf8").split("\n").filter(line => line.startsWith("{"))
        const built = lines.map(line => JSON.parse(line)).filter(it => it.executable && it.target.name === "sandbox_live")
        console.log(built.at(-1).executable)')"

# The user of the tests may not be able to look into this folder.
folder="$(mktemp -d /tmp/kh-sandbox.XXXXXX)"
trap 'rm -rf "$folder"' EXIT
cp "$program" "$folder/tests"
chmod 755 "$folder" "$folder/tests"

as_user=()
if [[ "$(id -u)" -eq 0 ]]; then
    user="${KINHIN_SANDBOX_USER:-nobody}"
    as_user=(setpriv --reuid "$(id -u "$user")" --regid "$(id -g "$user")" --clear-groups)
    echo "sandbox test: running as $user, because the sandbox refuses root"
fi
cd "$folder"
${as_user[@]+"${as_user[@]}"} env HOME=/nonexistent "$folder/tests" --ignored --nocapture "$@"
