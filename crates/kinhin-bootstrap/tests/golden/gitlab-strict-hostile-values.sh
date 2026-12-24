set -euo pipefail

# GitLab runner 1 of 1
mkdir -p /opt/gitlab-runner/'kinhin-1'
cd /opt/gitlab-runner/'kinhin-1'
mkdir -p kinhin-shell
rm -f kinhin-shell/revoked
cat > kinhin-shell/bash <<'KINHIN_SHELL'
#!/bin/bash
kinhin_post() {
  printf %s "$CI_SERVER_TOKEN" |
    curl -q -sS --max-time 30 -o /dev/null -w "%{http_code}" -F "token=<-" "$CI_SERVER_URL/api/v4/runners$1"
}
kinhin_revoked="${0%/*}/revoked"
if [ ! -e "$kinhin_revoked" ]; then
  for kinhin_wait in 1 2 4 8 0; do
    kinhin_code=$(kinhin_post /reset_authentication_token) || true
    case "$kinhin_code" in 201 | 403) break ;; esac
    sleep "$kinhin_wait"
  done
  # 403: revoked already. Verify confirms it, so a proxy refusing only the reset is not taken for that.
  if [ "$kinhin_code" = 403 ] && [ "$(kinhin_post /verify)" = 403 ]; then kinhin_code=201; fi
  if [ "$kinhin_code" != 201 ]; then
    echo "kinhin: could not revoke the runner token (HTTP $kinhin_code); not running this job" >&2
    exit 1
  fi
  : > "$kinhin_revoked"
fi
PATH="$KINHIN_PATH"
kinhin_bash="$KINHIN_BASH"
unset CI_SERVER_TOKEN KINHIN_BASH KINHIN_PATH
exec "$kinhin_bash" "$@"
KINHIN_SHELL
chmod 0755 kinhin-shell/bash
printf '%s' 'tok'\''en$(id)`id`"\' | nohup /bin/bash -c '
  IFS= read -r CI_SERVER_TOKEN || true
  export CI_SERVER_TOKEN
  export CI_SERVER_URL="$1"
  export KINHIN_BASH="$(command -v bash)" KINHIN_PATH="$PATH"
  export PATH="$PWD/kinhin-shell:$PATH"
  "$0" run-single --description "$2" --executor shell \
    --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1 --shell bash --feature-flags FF_CONCRETE:false --feature-flags FF_SCRIPT_TO_STEP_MIGRATION:false < /dev/null
  # The token is still in this shell: hand it to curl on stdin, so no file holds it.
  for attempt in 1 2 3 4 5; do
    printf %s "$CI_SERVER_TOKEN" |
      curl -fsS -X DELETE "$1/api/v4/runners" -F "token=<-" >/dev/null && break
    sleep 2
  done
' /opt/gitlab-runner/gitlab-runner 'https://gitea.example.com/it'\''s $(touch pwned)' 'kinhin-1' > runner.log 2>&1 &
echo $! > runner.pid
echo "1 gitlab runner(s) started"