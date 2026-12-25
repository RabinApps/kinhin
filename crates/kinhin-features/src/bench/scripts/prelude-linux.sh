set -euo pipefail
export PATH="$HOME/.local/share/mise/shims:/opt/flutter/bin:/usr/local/bin:$PATH"
BENCH="${KINHIN_BENCH_FOLDER:-$HOME/kinhin-bench}"
mkdir -p "$BENCH"
cd "$BENCH"
