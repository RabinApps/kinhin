set -euo pipefail
export RUNNER_ALLOW_RUNASROOT=1
{{stop_agent}}
stop_agent 'Runner.Listener'

{{prelude}}
{{sandbox}}

# One Unix user per runner: its agent directory, _work and credentials are its own.
{{users}}# Register every runner before any starts serving jobs.
{{registrations}}if [ -z "{{slots}}" ]; then
  echo "kinhin: every runner failed to register" >&2
  exit 1
fi
# Now the registered runners start serving jobs.
runners_started=0
{{starts}}echo "$runners_started runners started"
