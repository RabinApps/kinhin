set -euo pipefail

# GitLab runner 1 of 1
mkdir -p "$HOME/gitlab-runner"/'kinhin-1'
cd "$HOME/gitlab-runner"/'kinhin-1'

printf '%s' 'tok'\''en$(id)`id`"\' | nohup /bin/bash -c '
  IFS= read -r CI_SERVER_TOKEN || true
  export CI_SERVER_TOKEN
  export CI_SERVER_URL="$1"
  "$0" run-single --description "$2" --executor shell \
    --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1 < /dev/null
  # The token is still in this shell: hand it to curl on stdin, so no file holds it.
  for attempt in 1 2 3 4 5; do
    printf %s "$CI_SERVER_TOKEN" |
      curl -fsS -X DELETE "$1/api/v4/runners" -F "token=<-" >/dev/null && break
    sleep 2
  done
' "$HOME/gitlab-runner/gitlab-runner" 'https://gitea.example.com/it'\''s $(touch pwned)' 'kinhin-1' > runner.log 2>&1 &
echo $! > runner.pid
echo "1 gitlab runner(s) started"