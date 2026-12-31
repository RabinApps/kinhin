# Kinhin Relay

How kinhin talks to Kinhin Relay, and how that compares with Relay's machine contract.

[← Back to README](../../README.md) · [Forge reference index](README.md) · [Setup guide](../relay.md)

> **Experimental.** Relay support is opt-in and has not run against a production Relay yet. See
> [Kinhin Relay](../relay.md).

## Overview

| | |
|---|---|
| Forge id | `kinhin-relay` |
| Hosting | Hosted (`https://relay.kinhin.dev`, the default) or self-hosted (`instance`). |
| Scope | The machine id Relay assigned when the Mac was claimed. |
| Source | `Sources/KinhinKit/Forges/Relay/` (`RelayWire.swift` holds every socket shape); runner start-up in `Sources/KinhinKit/Images/RunnerBootstrap/RunnerBootstrap+Relay.swift` |
| Contract | kinhin-relay `packages/machine-protocol/machine-contract.json` (OpenAPI 3.1), vendored in `Tests/RelayContract/` |
| Status | **Experimental.** Implemented and tested against the vendored contract and hand-written socket transcripts. |

## Auth

Sign-in is OAuth's device flow with client id `kinhin`: `POST /api/auth/device/code`, then
`POST /api/auth/device/token` until it is approved (`authorization_pending` and `slow_down` keep polling), then
`POST /api/machines/claim` with the access token, which returns the machine id, name and machine token. Every other
call sends the machine token as `Authorization: Bearer`. A 401 means the token was revoked.

## Endpoints used

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/openapi.json` | `info.x-clients.kinhin` `{min, max}`: the kinhin versions the server accepts |
| POST | `/api/auth/device/code`, `/api/auth/device/token` | Device sign-in |
| POST | `/api/machines/claim` | Enroll this Mac |
| GET | `/api/machines/me` | Token check (`kinhin auth status`, `doctor`), machine name and trial |
| GET, PUT | `/api/machines/me/settings` | `kinhin relay settings` |
| GET, PUT, DELETE | `/api/machines/me/workspaces[/{id}]` | `kinhin relay workspaces` |
| PUT | `/api/machines/me/sharing` | `kinhin relay share` |
| POST | `/api/machines/me/pause`, `/resume` | `kinhin pause` and `resume` |
| GET | `/api/machines/me/jobs`, `/jobs/{id}`, `/jobs/{id}/failure` | `kinhin relay jobs`; `/jobs?since=…` is also the finished-job history for `kinhin eta rebuild` (`RelayForge+History.swift`) |
| POST | `/api/machines/me/feedback` | `kinhin relay feedback` |
| GET (upgrade) | `/api/machines/connect` | The machine socket |

## Machine socket (protocol v2)

Effect RPC over a WebSocket, one JSON object per text frame. kinhin sends `Request {id, tag, payload, headers}`, `Ack`,
`Interrupt` and `Ping`; the gateway sends `Chunk`, `Exit` and `Pong`. Request ids are strings counted from `"0"` on each
socket.

1. `Connect` (stream): `{protocol: 2, machineId, client {name: "kinhin", version}, runnerVersion, device, pools,
   capabilities: [rotatesToken, hearsWaiting, jobFinished]}`. Its stream carries `run`, `paused`, `token`, `waiting`,
   `job_finished` and `upgrade_required` items. kinhin acks each Chunk after handling it and skips items of unknown
   types.
2. `Status` right after Connect, then every 25 seconds and whenever a pool's running count changes: running jobs per
   pool, the disk, and the runner version when it changed.
3. `JobUpdate` for each run: `started`, then `finished` (with usage) or `failed`; `declined` hands a run back before it
   starts.
4. `TokenSaved` after a rotated token is in the Keychain.

Close codes: 4000 (timeout) and drops reconnect; 4001 (revoked) and 4002 (replaced) stop and are shown; 4003 (upgrade)
and 1008 (protocol error) stop with the reason.

## Registration flow

Registration mode `pushed`: the forge doesn't mint tokens. A `run` item waits in `RelayListener` as queued demand
pinned to its pool. The engine spawns one instance per run and claims it, then starts `run.sh --jitconfig` from an
owner-only file that the runner deletes after reading. The runner writes its pid and exit status under
`$HOME/.kinhin-relay/`, and the engine probes that every 5 seconds to report the end of the job and delete the
instance.

## Open notes

- Only the first two pools in Connect get jobs for now: Relay routes to `pools[0]` as the machine's own place and to
  `pools[1]` as its VM place, whatever their OS. kinhin lists them most wanted first: Tart, then Apple container,
  then Docker, then the host. A third pool or later gets no Relay jobs until label routing lands.
- `labels` per pool are `self-hosted`, the OS, the architecture and `kinhin-<runtime>`, sent for every pool so label
  routing works once Relay has it.

Verified against kinhin-relay `a37e10a` on 2026-12-08.
