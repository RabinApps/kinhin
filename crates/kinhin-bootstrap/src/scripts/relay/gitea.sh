(umask 077; printf '%s' {{registration}} > .runner)
# JSON is YAML. The cache server is off: it would keep a store for this one job.
printf '{"runner":{"file":"%s/.runner","capacity":1},"cache":{"enabled":false},"host":{"workdir_parent":"%s/work"}}' \
  "$PWD" "$PWD" > config.yaml
