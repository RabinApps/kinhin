set -euo pipefail
sudo -n bash -s <<'KINHIN_AS_ROOT'
set -euo pipefail
{{install}}
KINHIN_AS_ROOT
