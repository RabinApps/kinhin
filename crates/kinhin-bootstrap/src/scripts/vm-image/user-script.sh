set -euo pipefail
kinhin_script="$(mktemp /tmp/kinhin-provision.XXXXXX)"
trap 'rm -f "$kinhin_script"' EXIT
printf '%s' {{text}} > "$kinhin_script"
bash "$kinhin_script"
