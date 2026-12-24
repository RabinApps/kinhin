set -euo pipefail

# GitLab runner 1 of 1
mkdir -p /opt/gitlab-runner/{{name}}
cd /opt/gitlab-runner/{{name}}
{{revoking_shell}}
printf '%s' {{token}} | nohup /bin/bash -c '
  IFS= read -r CI_SERVER_TOKEN || true
  export CI_SERVER_TOKEN
  export CI_SERVER_URL="$1"{{shell_path}}
  "$0" run-single --description "$2" --executor shell \
    --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1{{shell_flags}} < /dev/null
  {{deregister}}
' /opt/gitlab-runner/gitlab-runner {{url}} {{name}} > runner.log 2>&1 &
echo $! > runner.pid
echo "1 gitlab runner(s) started"
