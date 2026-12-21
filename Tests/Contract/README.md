# Daemon contract suite

Drives every RPC method of [docs/rpc-protocol.md](../../docs/rpc-protocol.md) against a real daemon over its socket,
using Node's test runner and no dependencies, so the same suite holds for any implementation.

```bash
swift build --build-system swiftbuild --product kinhin
node --test --test-timeout=240000 Tests/Contract/*.test.mjs
```

| Variable | Effect |
|---|---|
| `KINHIN_CONTRACT_BIN` | Daemon to test, run as `<bin> daemon`. Default: the Swift debug build. Its path must contain `/debug/` |
| `KINHIN_CONTRACT_CLI` | Client used for the `status --json` round-trip. Default: the daemon binary |
| `KINHIN_CONTRACT_SKIP_SLOW=1` | Skip the 120 s handler-timeout test |

Every call a test makes is also validated against [docs/schema/rpc.schema.json](../../docs/schema/rpc.schema.json) by
`schema.mjs` (a small validator for the schema's keyword subset): a request the daemon accepts and each answer it gives must
fit the method's types, objects closed. Pass `{ validate: false }` to `call` for a request that is deliberately off.

It takes about 2.5 minutes, almost all of it that one test.

## What the daemon under test must honor (debug builds)

`KINHIN_SUPPORT_DIR`, `KINHIN_INSTANCE_PREFIX` (`kct-` here), `KINHIN_TOKEN_STORE=env` with
`KINHIN_TOKEN_<ACCOUNT>`, `KINHIN_HEALING_TIMINGS=fast`, and the config's `tart_path`.

## Nothing real is touched

Each file runs a daemon in its own `/tmp/kct-*` directory with a private `HOME`. `tart` is `fake-tart.mjs` (no VM, no
guest, so no ssh), the forge is `fake-forge.mjs` on 127.0.0.1, and no Docker or Apple container runtime is configured.
The daemon does check the `tahoe-base` image's public registry for a newer version.

## Not covered

See "Verification" in the protocol document.
