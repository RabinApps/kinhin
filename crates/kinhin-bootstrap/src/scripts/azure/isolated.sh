set -euo pipefail
{{exports}}
{{prelude}}
{{forward}}

# One Unix user per runner: its agent directory, _work and credentials are its own.
{{users}}
# Register every runner before any starts serving jobs.
{{registrations}}
{{starts}}
{{check}}
echo "{{count}} azure pipelines agent(s) started"
