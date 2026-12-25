set -euo pipefail

export PATH="$HOME/.local/share/mise/shims:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1

# Homebrew formulas (casks included; guarded so re-runs no-op)
for f in 'php' 'awscli' 'yamllint' 'wget' 'dotnet-sdk' 'it'\''s'; do
  if ! brew list --versions "$f" >/dev/null 2>&1; then
    brew install "$f"
  fi
done

# mise pins — installed AND set globally so every runner shell sees them
mise use --global 'node@22' 'custom:tool@2' 'go@1.27.2'

# rust: guest-local mise cache (see above)
env -u MISE_CACHE_DIR mise use --global 'rust@stable'

# npm globals (guarded by the pinned spec, so re-runs no-op and a version change installs)

if ! npm ls -g --depth=0 'pnpm' >/dev/null 2>&1; then
  npm install -g 'pnpm'
fi

# corepack: packageManager-field support (pnpm/yarn per project)

corepack enable 2>/dev/null || true

# Ruby gems (user install; guarded so re-runs no-op)
for g in 'fastlane'; do
  if ! gem list -i "^$g$" >/dev/null 2>&1; then
    gem install --user-install "$g"
  fi
done

# Audit trail: verify every managed tool (output is logged)

node --version && npm --version && cargo --version && php --version && aws --version && pnpm --version && fastlane --version && yamllint --version && dotnet --list-sdks && go version || exit 1
