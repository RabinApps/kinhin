kinhin_as {{user}} sh -c '"$1" register --no-interactive {{ephemeral}}--instance "$2" --token-file "$3" --labels "$4" --name "$5" {{output}}; rc=$?; rm -f "$3"; exit $rc' sh '/opt/gitea-runner/gitea-runner' {{url}} \
    '/opt/gitea-runner/run-{{index}}/.kinhin-token' {{labels}} {{name}}
