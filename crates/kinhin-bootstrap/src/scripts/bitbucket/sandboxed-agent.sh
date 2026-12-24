exec > runner.log 2>&1
IFS="|" read -r WORKSPACE_UUID REPOSITORY_UUID RUNNER_UUID OAUTH_CLIENT_ID OAUTH_CLIENT_SECRET || true
export JAVA_HOME="$PWD/jdk"
export PATH="$JAVA_HOME/bin:$PATH"
mkdir -p work
set -- ./bin/start.sh --accountUuid "$WORKSPACE_UUID" --runnerUuid "$RUNNER_UUID" \
  --OAuthClientId "$OAUTH_CLIENT_ID" --OAuthClientSecret "$OAUTH_CLIENT_SECRET" \
  --workingDirectory "$PWD/work" --runtime linux-shell
if [ -n "$REPOSITORY_UUID" ]; then set -- "$@" --repositoryUuid "$REPOSITORY_UUID"; fi
exec "$@" < /dev/null
