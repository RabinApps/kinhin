CI_SERVER_TOKEN="$(cat .token)"
rm -f .token
export CI_SERVER_TOKEN
export CI_SERVER_URL="$1"
exec ./runner run-single --description "$2" --executor shell --shell bash \
  --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1 --wait-timeout 300 > run.log 2>&1
