# Kinhin Relay machine contract

`machine-contract.json` is kinhin-relay's machine API (OpenAPI 3.1), vendored
from `packages/machine-protocol/machine-contract.json` at kinhin-relay commit
`a37e10a`. It covers the HTTP endpoints kinhin calls and, in
`components.schemas`, every machine-socket frame of protocol v2. The same file
is served live at `/api/openapi.json`, whose `info.x-clients.kinhin` range
kinhin checks at sign-in and before each connect.

- `RelayContractTests` checks the frames kinhin encodes against these schemas,
  and decodes example frames built from them.
- `transcripts/` holds socket transcripts that `RelayTranscriptReplayTests`
  replays through `RelayListener`. They are hand-written in the contract's shape
  until kinhin-relay's CI exports recorded ones; drop those in beside them.

To update: copy the new file over this one, note the commit above, and run
`swift test --filter 'RelayContract|RelayTranscript'`.

## Transcript format

A JSON object: `setup` (the fleet and versions) and `steps`, run in order.

| Step | Does |
| --- | --- |
| `{"server": FRAME}` | The gateway sends `FRAME`. |
| `{"client": FRAME}` | kinhin's next frame (Pings skipped) must contain `FRAME`; `"*"` matches any value. |
| `{"engine": "claim", "runner": R, "pool": P, "expect": JIT}` | The engine claims a run for runner `R` in pool `P` (`expect` null: none waits). |
| `{"engine": "started", "runner": R, "cpus": N, "memoryMB": M}` | The runner started. |
| `{"engine": "usage", "runner": R, "cpuPercent": C, "memoryMB": M}` | One usage sample (Tart: a share of the VM). |
| `{"engine": "ended", "runner": R, "succeeded": B, "message": S}` | The runner ended. |
| `{"engine": "tick"}` | One heartbeat. |
| `{"close": CODE}` | The gateway closes the socket. |
| `{"expect": {...}}` | The listener's state: `connected`, `paused`, `pausedBy`, `queued`, `running`, `waiting`, `finished`, `error`, `connections`, `saved`. |
