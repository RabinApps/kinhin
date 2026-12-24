cd '/opt/gitea-runner/run-{{index}}'
# Keep a copy of each task's log in joblogs/ as the job runs (the Gitea API has no log).
{{start}} {{user}} sh -c 'trap '\'''\'' HUP; /opt/gitea-runner/gitea-runner daemon --config config.yaml > daemon.log 2>&1 </dev/null' \
    >/dev/null 2>&1 </dev/null &
