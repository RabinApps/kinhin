# Monitoring the fleet

How to tell whether kinhin is healthy, where its evidence lives, and what to do about the warnings it writes. This page
is for the person who runs a fleet on a Mac. It links to the guides that own each detail rather than repeating them:
[the healing agent](healing.md) (what kinhin fixes on its own), [telemetry](telemetry.md) (turning on the metrics
endpoint and OTLP export), and [alerts](alerts.md) with [`docs/telemetry/kinhin-alerts.yml`](telemetry/kinhin-alerts.yml)
(the Prometheus alert rules).

[← Back to README](../README.md) · [Healing](healing.md) · [Telemetry](telemetry.md) · [Alerts](alerts.md)

## What to watch

Check these in order. The first two take seconds.

| Signal | Healthy | Look at it when |
| ------ | ------- | --------------- |
| Engine and daemon (`kinhin status`) | `engine: running`, VMs listed as `ready` | `fleet poll failed: could not connect` in the log (the daemon is down) |
| Queue depth and age | Queue drains; age stays near seconds | Queue grows while desired capacity is not reached |
| Healing awaiting approval (`kinhin heal`) | None | Any entry in `waiting` or `surfaced` (see [healing](healing.md)) |
| Prometheus target `kinhin` | `up` | `down` or a scrape error |
| Grafana dashboard `Kinhin fleet` | Panels render with data | Empty panels with Prometheus up (datasource or time-range problem) |
| Warnings and errors in the fleet log | Only the known patterns below, at low counts | A new pattern, or a known one whose count jumps |

## Where the evidence lives

Everything is local to the Mac. Nothing here needs a network call except the GitHub calls kinhin itself makes.

| Path | What it holds | Notes |
| ---- | ------------- | ----- |
| `~/Library/Application Support/Kinhin/logs/kinhin.log` | The fleet log. Lines look like `YYYY-MM-DD HH:MM:SS [level] [component] message` | Levels are `info`, `warn`, `error`. Components include `engine`, `scaleset`, `forge`, `healing`, `app`, `rpc`, `usage`, and per-instance tags `[kinhin-<id>]` |
| `~/Library/Application Support/Kinhin/state/healing.json` | The healing journal (the last 100 entries) | Owner-only. Read it with `python3`, and print only the fields you need |
| `~/Library/Application Support/Kinhin/state/fleet.json` | The fleet state | Owner-only |
| `~/Library/Application Support/Kinhin/state/baked-images.json` | Which images have been baked | |
| `~/Library/Application Support/Kinhin/config.yaml` | The config | Owner-only. Read it; change it only after a deliberate decision, then run `kinhin config reload` |
| `~/Library/Application Support/Kinhin/daemon.sock` | The daemon's RPC socket | The CLI talks to the daemon through it |

Read the log from the end, and count by pattern rather than reading it whole. The log grows across days; a 24-hour view
is the useful unit for a health check.

## Daily commands

```bash
kinhin status              # engine state, queue depth and age, host load, VMs
kinhin heal                # healing entries: fixed, waiting for you, and surfaced
```

`kinhin heal approve ID` and `kinhin heal dismiss ID` change state. Run them only when you have decided to, never as part
of a routine check.

For the 24-hour warning counts, filter the log by timestamp and group by pattern:

```bash
LOG="$HOME/Library/Application Support/Kinhin/logs/kinhin.log"
CUT=$(date -v-24H '+%Y-%m-%d %H:%M:%S')
awk -v c="$CUT" 'substr($0,1,19) >= c' "$LOG" | grep -E '\[(warn|error)\]' \
  | sed -E 's/^[0-9-]+ [0-9:]+ //; s/kinhin-[0-9-]+/kinhin-<id>/g' | cut -c1-100 | sort | uniq -c | sort -rn | head -20
```

## Prometheus

kinhin exports its metrics on `127.0.0.1:9464` (the endpoint shows only current values). Prometheus on
`127.0.0.1:9090` scrapes the job `kinhin` every 15 seconds and keeps the history. Its config is
`~/.homebrew/etc/prometheus.yml`.

```bash
curl -s 'http://127.0.0.1:9090/api/v1/targets'                  # the kinhin target should report "health":"up"
curl -s 'http://127.0.0.1:9090/api/v1/query?query=up'           # one line per job
curl -s 'http://127.0.0.1:9090/api/v1/query?query=kinhin_queue_depth'
```

Restart Prometheus after changing its config: `brew services restart prometheus`.

**Metric names.**

- Fleet: `kinhin_fleet_running`, `kinhin_fleet_desired`, `kinhin_fleet_active`, `kinhin_fleet_paused`,
  `kinhin_queue_depth`, `kinhin_queue_age`, `kinhin_pool_capacity`, `kinhin_healing_awaiting_approval`
- Jobs: `kinhin_jobs_picked_up_total`, `kinhin_job_queue_wait_duration_bucket`
- Runners: `kinhin_runner_provision_duration_bucket`, `kinhin_runner_teardown_duration_bucket`,
  `kinhin_runner_cpu_utilization`, `kinhin_runner_memory_usage`, `kinhin_runner_memory_limit`, `kinhin_runner_disk_usage`
- Host: `kinhin_host_cpu_utilization`, `kinhin_host_memory_usage`, `kinhin_host_memory_limit`, `kinhin_host_disk_free`,
  `kinhin_daemon_uptime`
- Reliability: `kinhin_spawn_failures_total`, `kinhin_reconcile_duration_bucket`, `kinhin_reconcile_last_success`,
  `kinhin_forge_api_requests_total`, `kinhin_forge_rate_limit_remaining`, `kinhin_forge_rate_limit_limit`

**Labels:** `kinhin_pool`, `kinhin_forge`, `kinhin_image`, `kinhin_runner_labels`, `http_response_status_class`.

**Known gap.** `kinhin_queue_age` and `kinhin_fleet_running` can lag the CLI after the daemon restarts. When they disagree
with `kinhin status`, trust the CLI for the current state, then re-query after a few minutes before drawing a conclusion
from the gauge.

## Grafana

Grafana runs at `http://localhost:3000` (Homebrew). Provisioning lives in `~/.homebrew/share/grafana/conf/provisioning/`
and loads only at startup, so restart after changing it: `brew services restart grafana`.

- Datasource `Kinhin Prometheus` (uid `kinhin-prometheus`) points at `http://127.0.0.1:9090`.
- Dashboard `Kinhin fleet` (uid `kinhin-fleet`, folder Kinhin) is generated, not hand-edited. Its generator is
  `~/Projects/agent-router/dashboards/make_kinhin_dashboard.py`, which writes `dashboards/kinhin.json`. Change the
  generator and regenerate. Rows: Fleet, Jobs, Runners, Host, Reliability.
- Grafana's HTTP API needs a login. Do not put a password in scripts or docs. Use the local secrets broker with an agent
  token kept outside the repo, and never print the token. Dashboard creation is not possible through the broker, so
  regenerate the JSON and re-provision.

A quick reachability check is `curl -s -o /dev/null -w '%{http_code}\n' http://localhost:3000/api/health`, which returns
`200` when Grafana is up.

## Known warning patterns

Counts are from one 24-hour window of the log and will drift. The meaning and action are the part to keep.

| Pattern (log text) | Typical count / 24 h | Meaning | Action |
| ------------------ | -------------------- | ------- | ------ |
| `orphan sweep could not list docker` and `could not list docker instances` | 650+ | The Docker socket is missing. kinhin's sweep retries every few minutes | Harmless while Docker is off. Check `docker: enabled` in `config.yaml`. If Docker is on, start it, or turn it off |
| `refused a redirect to a different host or a downgrade to http` | varies | A security guard refused an unsafe redirect from a forge | Expected. Investigate only if it coincides with a forge outage |
| `scale-set session conflict` and `GitHub still holds a session` | ~30 to 90 | An earlier scale-set session is still held by GitHub | kinhin retries until it expires. Persistent for more than 10 minutes: check for a second kinhin on the same account |
| `Internet connection appears to be offline` | ~30 to 80 | Network loss to GitHub | kinhin serves the last snapshot. Nothing to do unless it lasts |
| `deleting runner ... cannot be deleted` (HTTP 422) | ~20 to 30 | The runner is still running a job | Expected. It is removed after the job ends |
| `runner registration failed ... Resource temporarily unavailable` | ~18 | Runner could not reach GitHub from inside the VM or container | Check the VM network and the container system. Repeats trigger healing |
| `runner registration failed ... ssh: connect to host ... port 22: Operation timed out` | varies | VM network or SSH | Check the VM is running and reachable |
| `tart clone xcode ... VM "xcode" does not exist` | ~9 | The base VM is missing | Healing asks for approval. Reply to the request, or bake the image |
| `ephemeral watch timed out; deleting VM`, `runners never registered; deleting VM` | ~27 | kinhin recycles a VM that never registered | Expected. Watch for a rising count |
| `warm instance ... was stopped outside kinhin` | varies | Someone or something stopped a warm VM | kinhin removes the record and starts a replacement |
| `linux/amd64 runs under Rosetta` | ~12 to 33 | An amd64 image is slow on Apple Silicon | Prefer arm64 images |
| `base image tag is mutable` | ~25 | `:latest` can change under you between bakes | Pin a digest or a dated tag for reproducible bakes |
| `appleContainer runners failed to start repeatedly; holding new ones` | ~10 | Container runners are failing, and kinhin pauses them | Check the healing journal; see the next row |
| `container.docker is on but the image has no dockerd` (in a healing entry) | 1 | The container image was built without dockerd | Yours to fix: `kinhin image prepare --container` |

## Healing tiers

Every healing fix has one tier. The tier decides who acts. See [the healing agent](healing.md) for the full table.

- **Automatic:** kinhin runs it on its own. Examples: recycle a stopped warm instance, re-attach an account after a
  timeout, start the container system.
- **Approval:** kinhin waits for you. Examples: prune images, install or repair a runtime, repair Tart.
- **Yours:** only you can do it, and kinhin shows the command. Examples: a new account token, an image bake.

Monitoring means reporting approval and "yours" items to the person who can act on them. It does not mean approving them.
Approve or dismiss only after reading the entry in `kinhin heal` and deciding.

## Restarting things

| What | Command | When |
| ---- | ------- | ---- |
| Prometheus | `brew services restart prometheus` | After changing `~/.homebrew/etc/prometheus.yml` |
| Grafana | `brew services restart grafana` | After changing provisioning files |
| Config | `kinhin config reload` | After editing `config.yaml` (no restart needed) |
| kinhin itself | Quit and reopen the app | Only when the daemon is down (`could not connect to daemon`), and only with the user's agreement |

A restart of kinhin interrupts running jobs. Check the queue first.
