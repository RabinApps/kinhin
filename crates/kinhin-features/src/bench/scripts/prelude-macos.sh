set -euo pipefail
export PATH="$HOME/.local/share/mise/shims:/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:$PATH"
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1
# `gem install --user-install` puts programs here, which no login adds to the path.
if command -v ruby >/dev/null 2>&1; then
  gem_bin="$(ruby -e 'print Gem.user_dir' 2>/dev/null || true)/bin"
  export PATH="$gem_bin:$PATH"
fi
BENCH="${KINHIN_BENCH_FOLDER:-$HOME/kinhin-bench}"
mkdir -p "$BENCH"
cd "$BENCH"
