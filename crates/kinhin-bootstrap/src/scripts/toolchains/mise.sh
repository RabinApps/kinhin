# mise bootstrap (Linux base images don't ship it) + shims on PATH. /usr/local/bin is root's: a tart
# guest's admin user installs through sudo (`env` because sudo resets the environment).
if ! command -v mise >/dev/null 2>&1; then
  curl --proto-redir '=https' --tlsv1.2 -fsSL https://mise.run | {{sudo}}env MISE_INSTALL_PATH=/usr/local/bin/mise sh
fi
export PATH="$HOME/.local/share/mise/shims:$PATH"
printf '%s\n' 'export PATH="$HOME/.local/share/mise/shims:$PATH"' | {{sudo}}tee /etc/profile.d/kinhin-mise.sh > /dev/null
