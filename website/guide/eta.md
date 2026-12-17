# Queue ETA

The ETA store keeps finished-job timings and estimates how long the fleet's
current queue will take to clear, plus per-job and per-step estimates for the
Fleet tab and pipeline sheet. It is off by default.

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
credentials. A change to `eta:` takes effect when the daemon reloads the config
and rebuilds the engine.

When `eta.enabled` is `false`, the daemon answers ETA calls with an empty store.
The CLI reports `ETA: off`, and the Fleet tab's ETA card says **Off**.

## Commands

```bash
kinhin eta status          # store state and queue-clear estimate
kinhin eta status --json   # machine-readable payload
kinhin eta clear --yes     # empty the store
kinhin eta rebuild --yes   # rebuild from persisted history and forge job durations
```

`status` is the default subcommand, so `kinhin eta` means the same thing. It
works only while a daemon is running. Without one, it prints a hint and exits
with the `needsAttention` code (1). With `--json`, the payload includes an
`error` field with `"no daemon running"`. For `status`, `--quiet` prints nothing;
the exit code is still the answer.

### Status text and JSON

`kinhin eta status` prints one line. While the store is below `min_samples`, the
line shows how many finished jobs it has recorded so far:

```text
ETA: enabled, store not built, 0 of 20 finished jobs recorded, not enough samples for an estimate
ETA: enabled, store built, 12 of 20 finished jobs recorded, not enough samples for an estimate
```

Once there are enough samples, the line shows the estimate, rounded to the
nearest quarter second, and its confidence level:

```text
ETA: 20 samples, 74.35 s typical, 71.0 s median — queue: 5 jobs, capacity: 8 jobs, 46.5 s to clear (confidence: medium)
```

The CLI rounds `estimatedClearSeconds` to the nearest quarter second in both
the text line and `--json`. The daemon payload keeps the unrounded value.
Daemons that predate confidence omit the `(confidence: …)` suffix.

`--json` includes the same sample fields even when the store is still building:

```json
{
  "enabled" : true,
  "storeBuilt" : true,
  "samples" : 12,
  "minSamples" : 20,
  "lookbackDays" : 30
}
```

When the store has at least `min_samples`, the payload also has a `queueClear`
object:

```json
{
  "enabled" : true,
  "storeBuilt" : true,
  "samples" : 20,
  "minSamples" : 20,
  "lookbackDays" : 30,
  "queueClear" : {
    "samples" : 20,
    "typicalDurationSeconds" : 74.35,
    "medianDurationSeconds" : 71,
    "queueDepth" : 5,
    "effectiveJobCapacity" : 8,
    "estimatedClearSeconds" : 46.5,
    "confidence" : "medium"
  }
}
```

`queueClear.estimatedClearSeconds` is absent when the queue is empty.
`queueClear.confidence` is `low`, `medium` or `high` (see
[Confidence](#confidence) below). A fresh store reports `storeBuilt: false`;
this is not an error.

### Clear and rebuild

`clear` and `rebuild` change the store. Without `--yes` they only report what
they would do and exit 0. With `--yes` they need a running daemon and exit 4
when none answers. When the daemon answers, `--json` returns an action payload
with `action`, `result` (`ok`, `would` or `nothing`) and `message`.

- `kinhin eta clear --yes` empties the finished-job and step history and marks
  the store as not built.
- `kinhin eta rebuild --yes` replaces the stored history with the merged
  finished-job timings from three sources: the persisted history, the timings
  the daemon has captured since it started, and the recent finished jobs of
  attached forges that can list history (GitHub, GitLab, Gitea 1.25+,
  Buildkite, Azure DevOps and Bitbucket list finished jobs within
  `lookback_days`; Azure DevOps reads only a bounded recent window of
  completed job requests). Forgejo is skipped because its API has no job list
  with reliable per-job times. A job in more than one source is kept once,
  preferring the persisted or captured record because it knows the job's
  runtime. Forge records have an unknown runtime, so a history rebuilt only
  from a forge reports low confidence until more jobs finish. The rebuild
  works after a restart from the persisted history even when the daemon has
  captured nothing in this run. If no source has a record (for example, after
  `kinhin eta clear --yes` with no forge history), it leaves the stored
  history as it is and reports `nothing to rebuild: no persisted history or
  forge finished-job durations were found; stored history is unchanged`.
  `--json` uses `result: "nothing"`. If ETA is off, it says that
  `eta.enabled` must be turned on instead.

## Fleet tab card

The app's **Fleet** tab shows a **Queue ETA** card under the status block. Its
info button opens a short explanation of how the estimates are computed. It
updates with the fleet status poll while the fleet runs. It is hidden when the
fleet is stopped or unreachable, or when the backend does not answer ETA status
(an older daemon).

The card has four states:

| State | Subtitle | Content |
| --- | --- | --- |
| Off | `Off` | `Set eta.enabled: true in config.yaml to record finished-job timings.` |
| Store empty | `Store empty` | `No finished jobs recorded yet. Timings appear as jobs finish.` |
| Building samples | `Building samples` | `12 of 20 finished jobs recorded`, then `The estimate appears once 20 finished jobs are recorded.` |
| Ready | `From 24 finished jobs · last 30 days` | `≈ 1m 18s to clear 5 queued jobs`, then `Mean 1m 18s · median 1m 12s · 8 job slots`, then the confidence indicator (`High confidence`) |

When the queue is empty in the ready state, the card says `Queue is empty —
nothing to clear`. The counts in the card come from the same `samples`,
`minSamples` and `lookbackDays` fields as the CLI JSON. An older daemon that
does not report `confidence` shows no indicator.

## Per-job and per-step estimates

In the ready state, the app also shows estimates in the places that list jobs
and steps:

- **Queued work** rows show each job's estimated finish, from the next free
job slot for its runtime and that runtime's mean duration.
- **Current jobs** rows show each running job's estimated time left, from the
mean duration of its runtime minus the time it has already run.
- The **pipeline sheet** shows each job's time left or expected duration, and
each step's time left or expected duration. Step estimates use finished-step
durations with the same name, preferring the job's runtime when samples exist.

Only successful jobs and steps feed these estimates. Finished jobs, finished
steps, and older daemons without the new fields show no estimate.

## How the estimate is computed

`kinhin eta status` needs at least `min_samples` finished-job samples within
`lookback_days`. It reports the overall mean (typical) and median job duration.

For the queue-clear estimate, queued jobs are grouped by runtime. A runtime
uses its own mean duration when it has at least `min_samples` samples; otherwise
it uses the overall mean. Each runtime uses its own job slots: its share of the
instance cap (per-runtime caps in a mixed fleet, else the fleet cap) times
`max(1, runners_per_vm)`. Jobs already running occupy slots first, with their
remaining time:

```text
remaining_running = max(0, typical_seconds - elapsed_seconds)
                    (typical_seconds when the forge gave no start time)
```

Each queued job takes the next free slot for its runtime and finishes after
`typical_seconds`. The queue-clear estimate is the finish time of the last
queued job, which is the same value shown on the last queued job row. The
result is the largest finish time across the runtimes that have queued jobs,
since runtimes drain in parallel. When a runtime has queued jobs but no job
slots, when the queue is empty, or when there are too few samples,
`estimatedClearSeconds` is absent. `effectiveJobCapacity` reports the fleet's
total job slots.

Only successful finished jobs count as samples. Failed, cancelled, timed-out
and skipped jobs are kept in the store with their outcome, but they do not
count toward `samples` or the mean and median durations. Jobs whose forge
did not report an outcome still count.

## Confidence

Every queue-clear estimate has a confidence level: `low`, `medium` or `high`.
It is in `queueClear.confidence` in `--json`, in the `(confidence: …)` suffix
of the status line, and as an indicator in the Fleet tab's ETA card. It does
not change `estimatedClearSeconds`; it tells you how much to trust it.

Three signals set the level, and the weakest signal decides it:

- **Sample spread.** The middle half of the durations (the interquartile
  range) divided by the median. Above `0.75` is low, above `0.35` is medium,
  otherwise high. Fewer than two samples has no measurable spread and is low.
- **Recency.** How old the newest sample is against `lookback_days`. Older
  than half the lookback window is low, older than a quarter is medium,
  otherwise high.
- **Runtime mix.** Samples whose runtime is not a known runtime: more than a
  quarter of them is low, any of them is medium. A queued runtime that has
  fewer than `min_samples` own samples, and so uses the overall mean instead,
  is also medium. Queued jobs with an unknown runtime count the same way.

An estimate is low confidence when the durations vary widely, when the newest
sample is stale, or when many samples have no known runtime. For example, if
`lookback_days` is 30 and the newest sample is 20 days old, confidence is low.
To raise confidence, let more finished jobs be recorded, set `min_samples`
higher, or shorten `lookback_days` so the estimate uses fresher samples.

Confidence is computed whenever `queueClear` is present, including when the
queue is empty (the job-duration summary is still shown).
