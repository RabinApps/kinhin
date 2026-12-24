set -euo pipefail
# A daemon left from an earlier registration would keep running beside the new one.
{{stop_agent}}
stop_agent 'gitea-runner' 'daemon'

# Gitea/Forgejo runner 1 of 1
mkdir -p "/opt/gitea-runner/run-1"
cd "/opt/gitea-runner/run-1"
rm -f .runner
(umask 077; printf '%s' {{token}} > .kinhin-token)
"/opt/gitea-runner/gitea-runner" register --no-interactive \
    --instance {{url}} \
    --token-file .kinhin-token \
    --labels {{labels}} \
    --name {{name}} >/dev/null
rm -f .kinhin-token
# Keep a copy of each task's log in joblogs/ as the job runs: the Gitea API has no log, and kinhin
# streams these files into the pipeline view.
mkdir -p joblogs
printf 'log:\n  job:\n    dir: "%s/joblogs"\n' "$PWD" > config.yaml
nohup "/opt/gitea-runner/gitea-runner" daemon --config config.yaml > daemon.log 2>&1 < /dev/null &
