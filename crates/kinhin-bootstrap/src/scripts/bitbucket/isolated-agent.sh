IFS="|" read -r WORKSPACE_UUID REPOSITORY_UUID RUNNER_UUID OAUTH_CLIENT_ID OAUTH_CLIENT_SECRET <<< "$KINHIN_BITBUCKET_BUNDLE"
unset KINHIN_BITBUCKET_BUNDLE
{{launcher}}
runtime="$1"
if [ "$runtime" = auto ]; then
  case "$(uname -s)" in Darwin) runtime=macos ;; *) runtime=linux-shell ;; esac
fi
set -- ./runner.sh --accountUuid "$WORKSPACE_UUID" --runnerUuid "$RUNNER_UUID" \
  --OAuthClientId "$OAUTH_CLIENT_ID" --OAuthClientSecret "$OAUTH_CLIENT_SECRET" \
  --workingDirectory "$PWD/work" --runtime "$runtime"
if [ -n "$REPOSITORY_UUID" ]; then set -- "$@" --repositoryUuid "$REPOSITORY_UUID"; fi
exec "$@"
