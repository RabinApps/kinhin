# Ruby gems (user install; guarded so re-runs no-op)
for g in {{gems}}; do
  if ! gem list -i "^$g$" >/dev/null 2>&1; then
    gem install --user-install "$g"
  fi
done
