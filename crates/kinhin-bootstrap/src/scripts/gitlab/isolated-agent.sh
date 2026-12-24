export CI_SERVER_URL="$1"
kinhin_status=0
'/opt/gitlab-runner/gitlab-runner' run-single --description "$2" --executor shell \
  --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1 || kinhin_status=$?
{{deregister}}
exit "$kinhin_status"
