# Telemetry (OpenTelemetry)

kinhin can export metrics, traces and logs about the fleet and the jobs it runs over [OTLP](https://opentelemetry.io/docs/specs/otlp/),
and serve the metrics on a local Prometheus endpoint. It is **off by default**: until you turn it on, kinhin starts no exporter, opens no
port and sends nothing anywhere.

The OpenTelemetry Swift SDK is pinned to an exact release. Upstream marks traces stable and metrics and logs as still in development, so
expect the odd rough edge in those two signals, and treat this feature as beta.

## Turn it on

```yaml
telemetry:
  enabled: true
  endpoint: http://localhost:4318   # your collector (Grafana Alloy, the OpenTelemetry Collector, …)
```

That exports all three signals over OTLP/HTTP every 60 seconds. After you edit the file, run `kinhin config reload` (it asks first while the fleet runs; `--yes` leaves the question out). The running daemon applies the change in place: no
engine restart, no duplicate exporters, and a Prometheus port from the old settings is released first.

| Key | Default | Meaning |
| --- | --- | --- |
| `enabled` | `false` | Master switch. Nothing below does anything while it is false (except `log_format`). |
| `endpoint` | `http://localhost:4318` (`:4317` for gRPC) | Collector base URL, `http` or `https`. For HTTP/protobuf kinhin appends `/v1/metrics`, `/v1/traces` and `/v1/logs`. |
| `protocol` | `http/protobuf` | `http/protobuf` or `grpc`. |
| `export_interval_seconds` | `60` | Seconds between metric pushes and between span and log batches (1–3600). `export_interval` is accepted as an alias. |
| `signals` | all three | Any subset of `metrics`, `traces`, `logs`. |
| `resource_attributes` | none | Extra resource attributes. `service.name`, `service.version` and `telemetry.sdk.*` belong to kinhin and are rejected here. |
| `prometheus_listen` | off | `host:port`, or a bare port, which binds `127.0.0.1`. Serves `GET /metrics`. Needs `metrics` in `signals`. |
| `log_format` | `text` | `json` writes one JSON object per line to `kinhin.log` and stderr. Independent of `enabled`. |
| `job_attributes` | none | `[repository, workflow]` adds those dimensions to the job counters and histograms. See [Cardinality](#cardinality-and-privacy). |
| `sampling_ratio` | `1` | Share of job traces recorded and exported, from `0` to `1`. See [Sampling, severity, credentials and TLS](#sampling-severity-credentials-and-tls). |
| `log_level` | `info` | `debug`, `info`, `warn` or `error`: the lowest severity sent over OTLP. Independent of the local log. |
| `headers_keychain` | none | Name of a Keychain item holding a collector token, sent as `Authorization: Bearer <token>`. |
| `ca_file` | system roots | Absolute path (or `~/…`) of a PEM CA bundle that signs the collector's `https` certificate. Checked when the config loads. |
| `persist` | `false` | `true` queues spans and log records on disk, so they survive collector downtime and daemon restarts. |

Credentials are never read from `config.yaml`. Put collector headers in `OTEL_EXPORTER_OTLP_HEADERS` in the environment of the process that
runs the engine (for the daemon, its LaunchAgent environment). kinhin never logs them, and registers their values with the log redactor.

## Environment variables

Standard `OTEL_*` variables take precedence over the matching config key. The SDK does not apply them uniformly across signals, so kinhin
reads these itself and honours exactly this list:

| Variable | Effect |
| --- | --- |
| `OTEL_SDK_DISABLED=true` | Telemetry stays off whatever the config says. |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | Overrides `endpoint`. |
| `OTEL_EXPORTER_OTLP_{TRACES,METRICS,LOGS}_ENDPOINT` | A full per-signal URL, used as given (no path appended). |
| `OTEL_EXPORTER_OTLP_PROTOCOL` | `http/protobuf` or `grpc`. |
| `OTEL_EXPORTER_OTLP_HEADERS` | `key=value,key2=value2` request headers (credentials). |
| `OTEL_METRIC_EXPORT_INTERVAL` | Milliseconds (1000–3600000). |
| `OTEL_{METRICS,TRACES,LOGS}_EXPORTER=none` | Removes that signal. |
| `OTEL_RESOURCE_ATTRIBUTES` | `key=value,…`, merged over `resource_attributes`. |

The environment never turns telemetry **on**; only `telemetry.enabled: true` does. A value kinhin cannot use is ignored and logged as a warning.
`OTEL_SERVICE_NAME` is not honoured: the service is always `kinhin`, so dashboards keyed on it keep working.

### Resource attributes

Precedence, lowest to highest: host defaults (`host.name`, `host.arch`, `os.type`, `os.version`, `service.instance.id`), then
`resource_attributes`, then `OTEL_RESOURCE_ATTRIBUTES`, then kinhin's own identity (`service.name=kinhin`, `service.version`, and the SDK's
`telemetry.sdk.*`), which nothing can override.

## Sampling, severity, credentials and TLS

**Sampling.** `sampling_ratio: 0.1` records one job trace in ten. The decision is made once per job at its root span, from the trace ID, so
a kept trace is complete and a dropped one has no spans at all (its log lines carry no trace ID either). Metrics are never sampled. The
environment overrides it: `OTEL_TRACES_SAMPLER` (`always_on`, `always_off`, `traceidratio`, `parentbased_traceidratio`) with
`OTEL_TRACES_SAMPLER_ARG` (the ratio, 0 to 1). `kinhin telemetry status` shows the ratio when it is below 1.

**Log severity.** `log_level` filters only what is forwarded to the OTLP log pipeline. It is independent of the local log: the file, stderr
and the app's log view follow `Log.minLevel` (info), whatever `log_level` says, and a `debug` here sends debug records to the collector even
though the local file does not keep them.

**Collector token from the Keychain.** `headers_keychain: grafana-cloud` reads the item stored for that name and sends it as
`Authorization: Bearer <token>`, unless `OTEL_EXPORTER_OTLP_HEADERS` already sets `authorization`, which wins. The token is never in
`config.yaml`, is masked in logs, and is not shown by `status`. If the item is missing or the Keychain refuses, telemetry still starts
without the header and logs one warning naming the account. Store the token once (it is read by the daemon, so allow it when macOS asks):

```sh
security add-generic-password -U -s com.kinhin.runner -a telemetry:grafana-cloud -w
```

`-w` with no value prompts for it, so it stays out of your shell history. A config reload re-reads the item, so rotating the token restarts
the exporters.

**TLS.** `ca_file` (or `OTEL_EXPORTER_OTLP_CERTIFICATE`, which wins) makes kinhin trust only that CA bundle for the collector, over OTLP/HTTP
and gRPC, instead of the system roots. The file must exist and hold at least one PEM certificate, or the config does not load (a bad
environment value stops telemetry from starting instead). It has no effect on an `http` endpoint, and kinhin warns. Client certificates
(mTLS) are not supported.

**Persistence.** `persist: true` writes spans and log records to `~/Library/Application Support/Kinhin/telemetry-queue/` (owner-only) before
sending and deletes them once the collector accepts them, so an outage or a daemon restart does not lose them. The queue is capped at 32 MB
per signal (the oldest files go first) and anything older than 12 hours is dropped unsent. Metrics are not queued: they are cumulative, and
the next successful push carries the totals. Keep it off unless you need it; queued records hold job and repository names on disk.

## Metrics

Names use dots; Prometheus shows them with underscores (`cicd_worker_count`). Durations are in seconds, sizes in bytes, utilisation is a ratio.
Names and attributes follow the [OpenTelemetry CI/CD semantic conventions](https://opentelemetry.io/docs/specs/semconv/cicd/) where one
exists (`cicd.worker.*`, `cicd.pipeline.*`, `cicd.system.*`, `error.type`) and are `kinhin.`-prefixed otherwise.

| Metric | Kind | Attributes |
| --- | --- | --- |
| `cicd.worker.count` | gauge | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels` (sorted), `cicd.worker.state` (the lifecycle phase) |
| `kinhin.queue.depth` | gauge | `kinhin.account` |
| `kinhin.queue.pool.depth` | gauge | `kinhin.pool`. With `container.pools:`, the Apple container depth is one series per pool (`kinhin.container.pool`) |
| `kinhin.queue.age` | gauge | none. The oldest queued job; only while the forge reports when jobs were queued |
| `kinhin.fleet.desired`, `.active`, `.paused`, `.running` | gauge | none |
| `kinhin.pool.capacity` | gauge | `kinhin.pool` |
| `kinhin.warm_pool.size` | gauge | `kinhin.pool`, `kinhin.image` |
| `kinhin.warm_pool.claims`, `.evictions` | counter | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels`, `kinhin.forge` |
| `kinhin.jobs.picked_up` | counter | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels`, `kinhin.forge` |
| `kinhin.jobs.completed` | counter | the same, plus `cicd.pipeline.result` (+ `job_attributes`) |
| `cicd.pipeline.run.active` | gauge | none |
| `cicd.pipeline.run.duration` | histogram | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels`, `kinhin.forge`, `cicd.pipeline.result` (+ `job_attributes`) |
| `kinhin.job.queue_wait.duration` | histogram | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels`, `kinhin.forge` (+ `job_attributes`). Only with provider timestamps |
| `kinhin.runner.provision.duration` | histogram | the pool attributes plus `kinhin.runner.phase` (`clone`, `boot`, `register`) |
| `kinhin.runner.teardown.duration` | histogram | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels`, `kinhin.forge` |
| `kinhin.runner.cpu.utilization`, `.memory.usage`, `.memory.limit` | gauge | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels`. Aggregated over runners |
| `kinhin.runner.disk.usage` | gauge | `kinhin.pool`, `kinhin.image`, `kinhin.runner.labels`. Host disk the runner VMs occupy, summed over runners (tart reports whole GB); tart only |
| `kinhin.image.bake.duration` | histogram | `kinhin.image`, `kinhin.result` (`success`, `failure`). Derived per-project image bakes run by the daemon |
| `kinhin.image.bakes` | counter | the same |
| `kinhin.cache.size` | gauge | `kinhin.cache` (`toolchain`). Sampled at the daily cache sweep, so it can be up to a day old; absent until the first sweep |
| `kinhin.cache.prunes` | counter | `kinhin.result` (`success`, `failure`: some entries could not be deleted). One per daily sweep that pruned |
| `kinhin.host.cpu.utilization`, `.memory.usage`, `.memory.limit`, `.disk.free` | gauge | none |
| `process.cpu.utilization`, `process.memory.usage` | gauge | none (the daemon process) |
| `kinhin.forge.api.requests` | counter | `kinhin.forge`, `http.response.status_class` (`2xx`…`5xx`, `error`) |
| `kinhin.forge.rate_limit.remaining`, `.limit` | gauge | `kinhin.forge`, `kinhin.account` |
| `kinhin.healing.actions` | counter | `kinhin.healing.result` (`succeeded`, `failed`) |
| `kinhin.healing.awaiting_approval` | gauge | none |
| `kinhin.build.info` | gauge | `service.version` (value 1) |
| `kinhin.daemon.uptime` | gauge | none (seconds since the engine started) |
| `kinhin.reconcile.duration` | histogram | none (one control-loop pass) |
| `kinhin.reconcile.last_success` | gauge | none (Unix time of the last completed pass; alert on `time()` minus it) |
| `kinhin.reconcile.errors` | counter | none |
| `kinhin.spawn.failures` | counter | `kinhin.pool` |
| `kinhin.spawn.held` | gauge | `kinhin.pool`, `kinhin.spawn.hold_reason` (`backoff`, `disk_pressure`, `image_missing`: a named container pool whose image is not built, with `kinhin.container.pool`); absent when nothing is held |
| `kinhin.telemetry.export.failures` | counter | none |
| `cicd.system.errors` | counter | `error.type`, `cicd.system.component` (`lifecycle`, `forge`) |

**Named container pools.** With `container.pools:`, every series about an Apple container runner (workers, warm pool, jobs, run, queue-wait,
provision and teardown durations, runner CPU and memory, and the `kinhin.job` span) also carries `kinhin.container.pool`, the pool the
runner belongs to. A runner whose recorded pool is no longer configured counts as the default pool. Without `pools:`, and for every other
runtime, the attribute is absent. Pool names come from the config, so it stays bounded.

`error.type` is one of `clone_failed`, `boot_timeout`, `ssh_unreachable`, `registration_failed`, `runner_not_registered`, `instance_lost`,
`forge_api`, `rate_limited`, `teardown_failed`, `unknown`. Never the error text.

**The job result is the forge's, or `unknown`.** When a job ends kinhin asks the forge, once, what happened. GitHub, GitLab,
Buildkite, Gitea, Forgejo and Azure DevOps answer with the job's verdict and its own start and end times (GitHub also with its steps): `cicd.pipeline.result` is then
`success`, `failure`, `cancellation`, `timeout` or `skip`, the run duration uses the forge's times, and on GitHub the trace gets one span per
step. Bitbucket (its API does not say which runner took a step, so a step cannot be tied to a VM), a job the forge has not yet marked finished after a few short retries, and a job kinhin never saw running read
`unknown`. kinhin never guesses a verdict. The read happens while the instance is torn down, so it adds no delay. To learn which job a runner
took, kinhin asks the forge for the running jobs as soon as the runner turns busy; a job that finishes in about a second can still outrun
that and read `unknown`. `cicd.system.errors` counts kinhin's own failures, not failing workflows.

**Unavailable is not zero.** When a runtime or forge cannot supply a value, that series is absent. Today that means: per-runner disk use on
runtimes other than tart, and for a VM where tart reports no on-disk size, `kinhin.cache.size` before the first daily sweep or when
there is no cache directory, `kinhin.queue.age` and the queue-wait histogram on forges that do not report queue timestamps (GitHub does, through
the job's `created_at`), and CPU on the first sample after a start. SSH-ready is not timed apart from boot because the runtimes do not
separate them: `boot` covers both.

### Cardinality and privacy

VM names, job and run IDs and trace and span IDs are **never** metric attributes: they appear only on spans and log records. Metric attributes
come from small closed sets (pool, image, forge, account, phase, result, error type, component) and the sorted runner labels from your config.
Per-repository and per-workflow dimensions are off by default: in an org-scoped fleet they are unbounded, and each combination is a series
in Prometheus or Mimir. `job_attributes: [repository, workflow]` adds them (as `vcs.repository.name` and `cicd.pipeline.name`) to
`kinhin.jobs.completed`, `cicd.pipeline.run.duration` and the queue-wait histogram only, and only where the forge supplied the value. Turn them
on for a fleet with a known, small set of repositories; otherwise use traces, which carry them for free. Runner CPU and memory are aggregated per pool and image, never one series per VM.

Logs pass through the same redaction as the local log before export; tokens and registration secrets cannot reach a collector or the JSON log.
Spans and logs do carry repository, workflow and job names and VM names, so only point `endpoint` at a collector you trust with them.

## Traces

One trace per instance, from spawn to teardown. The root span `kinhin.job` carries `kinhin.vm.id`, `kinhin.runner.name`, `kinhin.pool`, `kinhin.image`,
`kinhin.forge`, `kinhin.runner.labels`, the forge's `cicd.pipeline.result` and the final `kinhin.result`. Children, each only where there is a real measurement:

- `provision`, `boot_ready`, `registration`, `run`, `teardown`: timed by kinhin with the monotonic clock.
- `queue_wait`: from the forge's queue timestamp to its start timestamp, only when the forge supplied both.
- `step`: one per step the forge reports for the finished job, with the forge's own start and finish times (GitHub).

On GitHub Actions the root span also gets `cicd.pipeline.run.id`, `kinhin.run.attempt`, `kinhin.job.id`, `cicd.pipeline.name`,
`cicd.pipeline.task.name` and `vcs.repository.name` once the running job is seen. A job that starts and finishes between two polls is still
counted (the forge's completion signal is used), but it has no `run` span and no run duration, because nothing observed its start.

With `runners_per_vm` above 1 an instance runs several jobs: the root keeps the first job's identifiers, and each further job is a child
`job` span with its own, so nothing is overwritten. `kinhin.jobs.picked_up` still counts the instance once.

## Logs

With `logs` selected, every log line also becomes an OTLP log record with its severity, `kinhin.component`, the VM (`kinhin.vm.id`) and job
(`kinhin.job.name`, `kinhin.job.id`) when known, and the trace and span of the lifecycle it came from. `log_format: json` writes the same context locally:

```json
{"component":"kinhin-1717000000-a1b2c3d4","level":"info","message":"booted at 192.168.64.5","span_id":"…","trace_id":"…","ts":"2026-10-29T18:00:00.000Z","vm":"kinhin-1717000000-a1b2c3d4"}
```

`kinhin logs` and the app read the in-memory log, which is unaffected; only the file and stderr change shape.

## Prometheus

```yaml
telemetry:
  enabled: true
  signals: [metrics]
  prometheus_listen: 127.0.0.1:9464
```

`GET /metrics` serves the current metrics, collected at scrape time. Nothing else is served. `prometheus_listen` binds exactly the address you
write: a bare port or `127.0.0.1` stays on this Mac. **Binding `0.0.0.0` or a LAN address lets anyone who can reach that port read your fleet
metrics (pool names, labels, queue and capacity numbers) with no authentication.** kinhin logs a warning when you do; put a firewall or an
authenticating proxy in front of it. If the port cannot be bound, telemetry stays off and the error is logged.

## Reaching the collector

The daemon runs on the Mac and sends to `endpoint`, so `localhost` means the Mac. That is the right address for a collector on the same host.
Runner VMs and containers are separate machines to the network: a loopback address is **not** reachable from them, which matters only if you
forward telemetry from inside a job yourself.

## Checking it works

`kinhin telemetry status` (add `--json` for scripts) asks the daemon what the pipeline is doing: which signals, where each goes
(credentials and query strings removed), the bound Prometheus address, and the last export problem. The SDK never throws export
errors, so kinhin reports them itself: each distinct problem is logged at most once a minute as `export problem: …`, counted in
`kinhin.telemetry.export.failures`, and shown by `status`. It exits 1 when exports failed in the last five minutes, or when the config
enables telemetry and no daemon runs.

## Grafana Alloy, dashboards and alerts

A collector on the same Mac, forwarding to Grafana Cloud (Mimir for metrics, Loki for logs, Tempo for traces):

```alloy
otelcol.receiver.otlp "kinhin" {
  http { endpoint = "127.0.0.1:4318" }
  grpc { endpoint = "127.0.0.1:4317" }
  output {
    metrics = [otelcol.processor.batch.default.input]
    logs    = [otelcol.processor.batch.default.input]
    traces  = [otelcol.processor.batch.default.input]
  }
}

otelcol.processor.batch "default" {
  output {
    metrics = [otelcol.exporter.otlphttp.cloud.input]
    logs    = [otelcol.exporter.otlphttp.cloud.input]
    traces  = [otelcol.exporter.otlphttp.cloud.input]
  }
}

otelcol.auth.basic "cloud" {
  client_auth {
    username = sys.env("GRAFANA_CLOUD_INSTANCE_ID")
    password = sys.env("GRAFANA_CLOUD_TOKEN")
  }
}

otelcol.exporter.otlphttp "cloud" {
  client {
    endpoint = sys.env("GRAFANA_CLOUD_OTLP_ENDPOINT")
    auth     = otelcol.auth.basic.cloud.handler
  }
}
```

and in `config.yaml`:

```yaml
telemetry:
  enabled: true
  endpoint: http://127.0.0.1:4318
  resource_attributes: {deployment.environment: home}
```

To scrape metrics instead of pushing them, set `prometheus_listen: 127.0.0.1:9469` and add
`prometheus.scrape "kinhin" { targets = [{__address__ = "127.0.0.1:9469"}]  forward_to = [prometheus.remote_write.cloud.receiver]  job_name = "kinhin" }`.

Ready-made files live in the repository: [`docs/telemetry/kinhin-dashboard.json`](https://github.com/RabinApps/kinhin/blob/main/docs/telemetry/kinhin-dashboard.json)
(import it in Grafana and pick your Prometheus data source) and [`docs/telemetry/kinhin-alerts.yml`](https://github.com/RabinApps/kinhin/blob/main/docs/telemetry/kinhin-alerts.yml)
(queue stuck, fleet below desired, errors, forge rate limit, host disk, export failing, paused). Both use the names OTLP ingestion produces,
where counters end in `_total`; kinhin's own `/metrics` endpoint exposes counters without it. A test keeps every metric name in these files
in step with the catalog above.

## Who exports

The process that hosts the engine owns the exporters: the daemon, foreground `kinhin start`, or the menu bar app when it runs its own engine
because no daemon is up. An app attached to a daemon exports nothing; the daemon already does. The daemon and `kinhin start` flush on SIGTERM
and Ctrl-C; the app flushes when you quit it (waiting at most a few seconds, so a dead collector cannot hold up the quit), and only when it owns
the exporters.

The app has a **Telemetry** card under **Advanced → App**. It shows whether telemetry is on, the signals, where each goes (credentials and query
strings removed), the Prometheus address and the last export problem, read from the app's own pipeline or, when a daemon runs the fleet, from the
daemon (the same data as `kinhin telemetry status`). Its switch sets `telemetry.enabled` in `config.yaml`, and its address field sets
`telemetry.prometheus_listen`; both edit only that line, keep your comments and other keys, and apply in place without restarting the engine.
Everything else (endpoint, signals, headers) stays in the file and the environment.

## Limitations

- **Step-level trace propagation is not implemented.** kinhin does not pass `TRACEPARENT` or a collector address into workflow steps. It
  needs a per-job runner hook, proof that context cannot leak between reused runners, and an explicitly reachable collector. Daemon-side traces
  are complete without it.
- Job metrics (`picked_up`, `completed`, the run duration and the `run` span) need ephemeral or scale-set runners, the ones kinhin watches
  until their job ends. A classic persistent runner (`vm.ephemeral: false`) has lifecycle timings but no job counters.
- Job identifiers, queue times and a verdict come from GitHub Actions, GitLab, Buildkite, Gitea, Forgejo and Azure DevOps. Bitbucket gets
  the lifecycle spans and timings kinhin measures itself, and a result of `unknown`. On Gitea and Forgejo the job's end time is the task's
  last update, and the task is found in the newest 100 tasks; Azure DevOps has no separate `timeout` result. Step spans exist for GitHub only (the others have no step list).
- Metrics and logs in the upstream SDK are still in development; pin and test before relying on them.
