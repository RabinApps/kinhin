# Homebrew taps
for tap in {{taps}}; do
  brew tap "$tap" 2>/dev/null || true
done
