if [ -x /usr/libexec/path_helper ]; then eval "$(/usr/libexec/path_helper -s)"; fi
for kinhin_dir in /usr/local/bin /opt/homebrew/sbin /opt/homebrew/bin "$HOME/.local/share/mise/shims"; do
  case ":$PATH:" in *":$kinhin_dir:"*) ;; *) if [ -d "$kinhin_dir" ]; then PATH="$kinhin_dir:$PATH"; fi ;; esac
done
export PATH
