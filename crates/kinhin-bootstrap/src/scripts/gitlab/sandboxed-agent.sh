exec > runner.log 2>&1
IFS= read -r CI_SERVER_TOKEN || true
export CI_SERVER_TOKEN
export CI_SERVER_URL="$1"
./gitlab-runner run-single --description "$2" --executor shell \
  --builds-dir "$PWD/builds" --cache-dir "$PWD/cache" --max-builds 1 < /dev/null
for attempt in 1 2 3 4 5; do
  printf %s "$CI_SERVER_TOKEN" |
    curl -fsS -X DELETE "$1/api/v4/runners" -F "token=<-" >/dev/null && break
  sleep 2
done
