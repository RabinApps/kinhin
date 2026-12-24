exec > agent.log 2>&1
IFS= read -r BUILDKITE_AGENT_TOKEN || true
export BUILDKITE_AGENT_TOKEN
if [ -n "$3" ]; then export BUILDKITE_AGENT_ACQUIRE_JOB="$3"; fi
exec ./buildkite-agent start --name "$1" --tags "$2"{{lifetime}} \
  --build-path "$PWD/builds" --plugins-path "$PWD/plugins" < /dev/null
