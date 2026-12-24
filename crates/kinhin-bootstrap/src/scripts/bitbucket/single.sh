set -euo pipefail

# Bitbucket runner 1 of 1
mkdir -p /opt/bitbucket-runners/{{name}}/work
cd /opt/bitbucket-runners/{{name}}
(umask 077 && printf '%s' {{bundle}} > credentials)
nohup /bin/bash -c '
  IFS="|" read -r WORKSPACE_UUID REPOSITORY_UUID RUNNER_UUID OAUTH_CLIENT_ID OAUTH_CLIENT_SECRET < "$1"
  # Read once, then gone: job steps must not find the client secret on disk.
  rm -f "$1"
  runner_command="$2"
  runtime="$3"
  if [ "$runtime" = auto ]; then
    case "$(uname -s)" in Darwin) runtime=macos ;; *) runtime=linux-shell ;; esac
  fi
  set -- "$runner_command" --accountUuid "$WORKSPACE_UUID" --runnerUuid "$RUNNER_UUID" \
    --OAuthClientId "$OAUTH_CLIENT_ID" --OAuthClientSecret "$OAUTH_CLIENT_SECRET" \
    --workingDirectory "$PWD/work" --runtime "$runtime"
  if [ -n "$REPOSITORY_UUID" ]; then set -- "$@" --repositoryUuid "$REPOSITORY_UUID"; fi
  exec "$@"
' bash /opt/bitbucket-runners/{{name}}/credentials /opt/bitbucket-runner/runner.sh 'linux-shell' \
  > runner.log 2>&1 < /dev/null &
echo $! > runner.pid
# A runner that dies at once (no JDK, bad path or credentials) must fail
# registration with its own output, not look started.
sleep 5
failed=0
if ! kill -0 "$(cat /opt/bitbucket-runners/{{name}}/runner.pid)" 2>/dev/null; then
  echo "bitbucket runner {{plain_name}} exited during start-up:"
  tail -n 20 /opt/bitbucket-runners/{{name}}/runner.log
  failed=1
fi
if [ "$failed" -ne 0 ]; then exit 1; fi
echo "1 bitbucket runner(s) started"
