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

## Settings and jobs

| Command | Does |
| --- | --- |
| `kinhin relay settings` | Shows sharing, workspaces, the cache sizes and expiry, and whether jobs may reach the local network. |
| `kinhin relay settings KEY VALUE` | Changes one: `sharing only-me\|anyone`, `workspaces ID,ID`, `cache-gb`, `cache-total-gb`, `cache-days`, `docker-cache-gb`, `local-network on\|off`. |
| `kinhin relay workspaces [add\|remove NAME]` | Lists, adds or removes the workspaces this Mac takes jobs from. |
| `kinhin relay share [only-me\|anyone]` | Shows or sets who may send it jobs. |
| `kinhin relay jobs [ID]` | A week of this Mac's Relay jobs, filtered with `--repo`, `--workflow`, `--result`, `--since`, `--before` and `--limit`; with an ID, that job's steps and failure log. `--json` prints Relay's JSON. |
| `kinhin relay feedback MESSAGE` | Sends feedback or a crash report to Relay (`--category bug\|idea\|other`). |

With several Relay accounts, pick one with `--account NAME`.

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
- The desktop app doesn't show Relay accounts yet. Use the CLI.
