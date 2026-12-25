if ! cp -cR "$HOME/azure-agent" "$HOME/azure-agents"/{{name}} 2>/dev/null; then
  rm -rf "$HOME/azure-agents"/{{name}}
  cp -a "$HOME/azure-agent" "$HOME/azure-agents"/{{name}}
fi
