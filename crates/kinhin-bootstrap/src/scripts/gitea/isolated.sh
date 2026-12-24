set -euo pipefail
{{stop_agent}}
stop_agent 'gitea-runner' 'daemon'

{{prelude}}{{sandbox}}
{{registrations}}# All registered; now start serving jobs.
{{starts}}
