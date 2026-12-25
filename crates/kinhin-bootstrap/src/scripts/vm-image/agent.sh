set -euo pipefail
{{prerequisites}}if [ ! -x "$HOME/{{directory}}/{{program}}" ]; then
  mkdir -p "$HOME/{{directory}}"
  cd "$HOME/{{directory}}"
  {{download}}
  {{install}}
fi
{{after}}echo "{{directory}} v{{version}} installed"
