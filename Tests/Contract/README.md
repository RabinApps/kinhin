# Daemon contract suite

Drives every RPC method of [docs/rpc-protocol.md](../../docs/rpc-protocol.md) against a real daemon over its socket,
using Node's test runner and no dependencies, so the same suite holds for any implementation. Both daemons pass it.

```bash
# The Swift daemon, on a Mac
swift build --build-system swiftbuild --product kinhin
node --test --test-timeout=240000 Tests/Contract/*.test.mjs

# The Rust daemon, on a Mac or Linux
cargo build -p kinhin-cli
KINHIN_CONTRACT_ENGINE=rust KINHIN_CONTRACT_BIN=target/debug/kinhin \
  node --test --test-timeout=240000 Tests/Contract/*.test.mjs
```

| Variable | Effect |
|---|---|
| `KINHIN_CONTRACT_BIN` | Daemon to test, run as `<bin> daemon`. Default: the Swift debug build. Its path must contain `/debug/` |
| `KINHIN_CONTRACT_ENGINE` | `swift` (default) or `rust`: what the daemon is written in. For `rust` the suite also accepts what [rpc-rust.schema.json](../../docs/schema/rpc-rust.schema.json) adds |
| `KINHIN_CONTRACT_RUNTIME` | What instances run on: `tart` (default on a Mac) or `docker` (default elsewhere) |
| `KINHIN_CONTRACT_CLI` | Client used for the `status --json` round-trip. Default: the daemon binary |
| `KINHIN_CONTRACT_SKIP_SLOW=1` | Skip the 120 s handler-timeout test |

Every call a test makes is also validated against [docs/schema/rpc.schema.json](../../docs/schema/rpc.schema.json) by
`schema.mjs` (a small validator for the schema's keyword subset): a request the daemon accepts and each answer it gives must
fit the method's types, objects closed. Pass `{ validate: false }` to `call` for a request that is deliberately off.

It takes about 2.5 minutes, almost all of it that one test.

## What the daemon under test must honor (debug builds)

`KINHIN_SUPPORT_DIR`, `KINHIN_INSTANCE_PREFIX` (`kct-` here), `KINHIN_TOKEN_STORE=env` with
`KINHIN_TOKEN_<ACCOUNT>`, `KINHIN_HEALING_TIMINGS=fast`, and the config's `tart_path`. For Docker, `KINHIN_DOCKER_PATH` or a
`docker` in `~/.docker/bin`.

## Where the two daemons differ

A test that depends on the daemon says so where it does. What differs on purpose:

- The Rust daemon answers more methods and fields: `x-methods` and `x-fields` in `rpc-rust.schema.json`.
- After SIGTERM the Rust daemon removes its socket. The Swift daemon leaves it, and the next one replaces it.

## Nothing real is touched

Each file runs a daemon in its own `/tmp/kct-*` directory with a private `HOME`. `tart` is `fake-tart.mjs` and `docker` is
`fake-docker.mjs` (no VM, no container, no guest, so no ssh), and the forge is `fake-forge.mjs` on 127.0.0.1. One of the two
runtimes is configured, never both. With Tart, the daemon does check the `tahoe-base` image's public registry for a newer version.

The Swift daemon prefers a `docker` in `/usr/bin` and the like to the one of the sandbox. With `KINHIN_CONTRACT_RUNTIME=docker` the
suite therefore refuses to test it on a machine with a real Docker.

## Not covered

See "Verification" in the protocol document.
