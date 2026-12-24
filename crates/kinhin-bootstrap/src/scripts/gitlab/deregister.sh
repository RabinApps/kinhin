# The token is still in this shell: hand it to curl on stdin, so no file holds it.
for attempt in 1 2 3 4 5; do
  printf %s "$CI_SERVER_TOKEN" |
    curl -fsS -X DELETE "$1/api/v4/runners" -F "token=<-" >/dev/null && break
  sleep 2
done
