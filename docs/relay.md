# Kinhin Relay (opt-in)

Connect this Mac to Kinhin Relay so it takes GitHub Actions jobs that Relay routes to it, alongside any forges you
already serve.

[← Back to README](../README.md) · [Forge support](forges.md) · [Relay API notes](forges/kinhin-relay.md)

> **Experimental, and opt-in.** Nothing on this page runs unless you sign this Mac in with `kinhin auth relay`. Without a
> Relay account kinhin behaves, sets up and reports exactly as before: no Relay pools, no Relay checks in `kinhin
> doctor`, no Relay settings in the config. Relay support needs Relay's machine protocol v2.

## What it does

Kinhin Relay holds a GitHub App for your organizations and decides which machine runs each job. With a Relay account,
kinhin keeps one socket open to Relay. When Relay sends this Mac a job, kinhin starts an instance in the matching pool,
starts GitHub's runner with the one-job config Relay sent, reports when the runner starts and ends, and deletes the
instance. You don't need a GitHub token on this Mac for Relay jobs.

- **Pools.** Each kinhin pool is offered to Relay as one Relay pool named after its runtime, most wanted first:
  `tart`, `appleContainer`, `docker`, then `host`. For now Relay sends jobs only to the first two: the first as this
  Mac's own place and the second as its VM place. A third pool or later gets no Relay jobs until Relay routes by
  label. Each pool says how many jobs it can take now and its instance size.
- **Busy or missing pools.** A job for a pool this Mac doesn't have, or that is already full, is handed back at once so
  Relay can send it to another machine. A job that waits ten minutes for an instance is handed back the same way.
- **Pause.** `kinhin pause` also pauses this Mac on Relay, and `kinhin resume` resumes it. Relay can pause the machine
  from its dashboard too; `kinhin status` shows who paused it.
- **Usage.** When a job ends, kinhin reports its CPU and memory use (the 95th percentile and the peak) so Relay can size
  later jobs.
- **Tokens.** The machine token lives in the Keychain. When Relay rotates it, kinhin saves the new one before it tells
  Relay, so a failed save never locks the Mac out.

## Sign in

```bash
kinhin auth relay
```

kinhin prints a code and opens Relay's approval page. Approve it there, and kinhin adds a `kinhin-relay` account named
`relay` to `config.yaml`, stores the machine token in the Keychain and tells the running daemon. Options:

| Flag | Meaning |
| --- | --- |
| `--server URL` | A self-hosted Relay (default `https://relay.kinhin.dev`). It must be `https://`, except on loopback. |
| `--account NAME` | Name the account something other than `relay`. |
| `--no-browser` | Print the approval link without opening a browser. |

The account in `config.yaml` holds only the server and the machine id:

```yaml
accounts:
  - name: relay
    forge: kinhin-relay
    scope: 8f0c3b9e-…          # the machine id
    instance: https://relay.example.com   # only for a self-hosted Relay
```

Remove it with `kinhin auth remove relay`.

### Sign in and start in one step

`kinhin start --relay URL` (or `KINHIN_RELAY_URL=URL kinhin start`) signs in to that Relay first when no account for it
has a token yet, then starts the fleet. Approve the code in the browser page it opens; the next run starts at once. For
a local Relay in development, run `nub run dev` in kinhin-relay and then:

```bash
KINHIN_RELAY_URL=http://localhost:3000 swift run kinhin start
```

Under `nub run dev` the approval page signs you in as a local developer by itself, so it shows the code and **Approve**
straight away. When an account named `relay` already points at another Relay, the new one is named after the host, such
as `relay-localhost`.

## Settings and jobs

| Command | Does |
| --- | --- |
| `kinhin relay settings` | Shows sharing, workspaces, the cache sizes and expiry, and whether jobs may reach the local network. |
| `kinhin relay settings KEY VALUE` | Changes one: `sharing only-me\|anyone`, `workspaces ID,ID`, `cache-gb`, `cache-total-gb`, `cache-days`, `docker-cache-gb`, `local-network on\|off`. |
| `kinhin relay workspaces [add\|remove NAME]` | Lists, adds or removes the workspaces this Mac takes jobs from. |
| `kinhin relay share [only-me\|anyone]` | Shows or sets who may send it jobs. |
| `kinhin relay jobs [ID]` | A week of this Mac's Relay jobs, filtered with `--repo`, `--workflow`, `--result`, `--since`, `--before` and `--limit`; with an ID, that job's steps and failure log. `--json` prints Relay's JSON. |
| `kinhin relay cache [clear]` | Shows the Relay jobs' tool caches on this Mac, or clears every tool cache and Docker cache volume. Jobs running now keep theirs. |
| `kinhin relay feedback MESSAGE` | Sends feedback or a crash report to Relay (`--category bug\|confusing\|feature_request\|other`). |

With several Relay accounts, pick one with `--account NAME`.

## Caches

Each repo has its own tool cache on this Mac: the runner's `RUNNER_TOOL_CACHE`, where `actions/setup-node`,
`setup-python` and the like install their tools. On a pool that runs Docker, each repo also has its own Docker cache: a
volume at `/var/lib/docker` that keeps pulled images and the BuildKit cache.

- Every job of the repo starts with the saved tool cache, restored from a copy of its own. Only jobs Relay marks as
  saving the cache (default-branch jobs) write it back, and only when they succeed, so a pull request can never
  change what later jobs restore.
- The Docker cache is mounted only for jobs that save the cache. Other jobs start with an empty Docker: dockerd writes
  its data directory, so sharing it would let them change it.
- The machine settings set the limits: `cache-gb` per repo (a larger tool cache isn't kept; `0` turns the tool cache
  off), `cache-total-gb` for every repo together (the least recently used go first), `cache-days` unused before a
  repo's caches expire, and `docker-cache-gb` per Docker cache volume (`0` turns it off). A change applies to the next
  job.
- `kinhin relay cache clear`, or **Clear Caches…** in the app's Settings, removes them all.

The caches live in `~/Library/Application Support/Kinhin/relay-cache/` and, for Docker, in Apple container volumes
named `docker-cache-kinhin-relay-…`.

## Isolation

A Relay machine takes jobs from many repositories, so its instances follow the fleet's [`isolation:`](isolation.md)
setting, which is `strict` unless you set it. Each instance runs one job. The per-repo caches above still apply.
`runner_sandbox` does not apply to Relay runners.

## The local network

With `isolation: strict` (the default), Relay jobs' macOS VMs always boot with softnet, whatever `local-network` says.
The setting takes effect with `isolation: shared` or `none`, set for the whole fleet: then Relay jobs' macOS VMs boot
with softnet (`tart run --net-softnet`) unless the machine setting `local-network` is on. With softnet they reach the
internet but not your local network or other VMs. The `local-network` setting applies to Relay jobs only;
`tart_softnet` still decides for every other pool. softnet needs a one-time setup, which
`kinhin setup repair softnet` does (it installs it with Homebrew and asks for your password to let it run as root).
Until then a Relay job that needs softnet is handed back to Relay with the reason, and Relay sends it to another
machine. Linux pools (Apple container and Docker) don't apply the setting yet.

## Versions

Relay says which kinhin versions it accepts. kinhin reads that range from the server's `/api/openapi.json` when you
sign in and before each connection. If this kinhin is older than the minimum, it stops taking Relay jobs and `kinhin
status` asks you to update. Relay can also ask mid-connection; the result is the same.

## When the connection ends

kinhin reconnects on its own after a drop or a timeout, waiting 1 to 30 seconds between failed attempts. It stops and
tells you when:

| Reason | What to do |
| --- | --- |
| Relay revoked the machine token, or the machine was removed | Sign in again: `kinhin auth relay`. |
| Another program connected as this machine (the kinhin-relay CLI, or kinhin on another Mac with the same token) | Stop the other program, then `kinhin stop && kinhin start`. |
| Relay needs a newer kinhin | Update kinhin. |
| Relay rejected kinhin's messages | Update kinhin; if it is current, send a report with `kinhin relay feedback`. |

## Limits

- Each Relay job gets its own instance; `runners_per_vm` doesn't apply.
- Runs waiting for an instance are not kept across a restart of kinhin. Relay sends them elsewhere once the socket
  drops.
- The Docker cache applies to Apple container pools that run Docker. Docker-runtime pools start each job with an
  empty Docker.
