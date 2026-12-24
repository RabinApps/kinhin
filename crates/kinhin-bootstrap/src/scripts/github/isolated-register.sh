# Runner {{index}} of {{count}}, as {{user}}.
cd '/opt/actions-runner-{{index}}'
{{write_token}}
if [ -f .runner ]; then
  kinhin_as {{user}} sh -c 'ACTIONS_RUNNER_INPUT_TOKEN="$(cat "$1")"; export ACTIONS_RUNNER_INPUT_TOKEN; ./config.sh remove >/dev/null 2>&1' sh '/opt/actions-runner-{{index}}/.kinhin-token' >/dev/null 2>&1 || true
fi
runner_slot_{{index}}=
if kinhin_as {{user}} sh -c 'ACTIONS_RUNNER_INPUT_TOKEN="$(cat "$2")"; export ACTIONS_RUNNER_INPUT_TOKEN; ./config.sh --url "$1" --labels "$3" --name "$4" --unattended --replace {{ephemeral}}--work "$5" >/dev/null; rc=$?; rm -f "$2"; exit $rc' sh {{url}} '/opt/actions-runner-{{index}}/.kinhin-token' \
  {{labels}} {{name}} '/opt/work-{{index}}' >/dev/null; then
  runner_slot_{{index}}=1
  kinhin_as {{user}} chmod 0600 .credentials .credentials_rsaparams .runner 2>/dev/null || true
else
  echo {{skipped}}"$?" >&2
fi
