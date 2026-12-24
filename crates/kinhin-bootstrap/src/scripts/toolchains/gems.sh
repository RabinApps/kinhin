# Ruby globals (guarded so re-runs no-op)
if ! command -v gem >/dev/null 2>&1; then
  {{sudo}}apt-get update -qq
  {{sudo}}apt-get install -y --no-install-recommends ruby
fi
for g in {{gems}}; do
  if ! gem list -i "^$g$" >/dev/null 2>&1; then
    {{sudo}}gem install --no-document "$g"
  fi
done
