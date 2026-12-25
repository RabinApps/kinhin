# Homebrew formulas (casks included; guarded so re-runs no-op)
for f in {{formulas}}; do
  if ! brew list --versions "$f" >/dev/null 2>&1; then
    brew install "$f"
  fi
done
