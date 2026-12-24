# Queue-clear ETA

The ETA store keeps finished-job timings and estimates how long the fleet's
current queue will take to clear. It is off by default.

## Turn it on

Add `eta:` to `~/Library/Application Support/Kinhin/config.yaml`:

```yaml
eta:
  enabled: true
  lookback_days: 30
  max_samples: 2000
  min_samples: 20
```

| Key | Default | Meaning |
| --- | --- | --- |
| `enabled` | `false` | Record finished-job timings and answer ETA queries. |
| `lookback_days` | `30` | Days of finished-job history to sample (1–365). |
| `max_samples` | `2000` | Maximum finished-job samples the store keeps (10–10000). |
| `min_samples` | `20` | Samples needed before an estimate is reported (1–500). |

`max_samples` must be at least `min_samples`. The store is a local SQLite
database at `~/Library/Application Support/Kinhin/eta.sqlite`. It holds no
credentials.

## Commands

```bash
kinhin eta status          # store state and queue-clear estimate
kinhin eta status --json   # machine-readable payload
kinhin eta clear --yes     # empty the store
kinhin eta rebuild --yes   # rebuild from the engine's captured job traces
```

`status` is the default subcommand. It works only while a daemon is running:
without one, it prints a hint and exits with the `needsAttention` code (1).
With `--json`, the payload carries `enabled`, `storeBuilt` and `queueClear`;
when no daemon answers it also carries `error: "no daemon running"`. `--quiet`
prints nothing.

`clear` and `rebuild` change the store. Without `--yes` they only report what
they would do and exit 0. With `--yes` they need a running daemon and exit 1
when none answers.

## How the estimate is computed

`kinhin eta status` needs at least `min_samples` finished-job samples within
`lookback_days`. It reports the mean (typical) and median job duration, then:

```
throughput = effective_job_capacity / typical_seconds
estimated_clear_seconds = queue_depth / throughput
```

`effective_job_capacity` is `min(max_runners, max_concurrent)` times
`max(1, runners_per_vm)`. When the queue is empty, or there are too few
samples, `estimatedClearSeconds` is absent. A new store reports
`storeBuilt: false`; this is not an error.
