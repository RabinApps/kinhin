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
