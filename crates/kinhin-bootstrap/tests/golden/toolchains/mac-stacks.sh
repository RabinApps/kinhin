set -euo pipefail

export PATH="$HOME/.local/share/mise/shims:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1

# Homebrew taps
for tap in 'leoafarias/fvm'; do
  brew tap "$tap" 2>/dev/null || true
done

# Homebrew formulas (casks included; guarded so re-runs no-op)
for f in 'fvm' 'cocoapods' 'watchman'; do
  if ! brew list --versions "$f" >/dev/null 2>&1; then
    brew install "$f"
  fi
done

# mise pins — installed AND set globally so every runner shell sees them
mise use --global 'java@temurin-17'

# npm globals (guarded by the pinned spec, so re-runs no-op and a version change installs)

if ! npm ls -g --depth=0 'eas-cli' >/dev/null 2>&1; then
  npm install -g 'eas-cli'
fi

if ! npm ls -g --depth=0 'vercel@50' >/dev/null 2>&1; then
  npm install -g 'vercel@50'
fi

# corepack: packageManager-field support (pnpm/yarn per project)

corepack enable 2>/dev/null || true

# Stack steps (version-pinned installs, e.g. fvm)
fvm install '3.24.0'
fvm global '3.24.0'

# Audit trail: verify every managed tool (output is logged)

fvm flutter --version && fvm list && watchman --version && pod --version && java -version && eas --version && vercel --version || exit 1
