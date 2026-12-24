# Gitea/Forgejo runner {{index}} of {{count}}, as {{user}}.
{{set_up_user}}
kinhin_as {{user}} mkdir -p '/opt/gitea-runner/run-{{index}}/joblogs'
printf 'log:\n  job:\n    dir: "%s/joblogs"\n' '/opt/gitea-runner/run-{{index}}' | kinhin_as {{user}} sh -c 'rm -f "$1" && cat > "$1"' sh '/opt/gitea-runner/run-{{index}}/config.yaml'
cd '/opt/gitea-runner/run-{{index}}'
{{write_token}}
$kinhin_sudo rm -f .runner
kinhin_as {{user}} sh -c '"$1" register --no-interactive --instance "$2" --token-file "$3" --labels "$4" --name "$5" >/dev/null; rc=$?; rm -f "$3"; exit $rc' sh '/opt/gitea-runner/gitea-runner' {{url}} \
    '/opt/gitea-runner/run-{{index}}/.kinhin-token' {{labels}} {{name}} >/dev/null
kinhin_as {{user}} chmod 0600 .credentials .credentials_rsaparams .runner 2>/dev/null || true
