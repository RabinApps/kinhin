# `config.yaml` JSON Schema

[config.schema.json](config.schema.json) is the contract for `config.yaml` (JSON Schema 2020-12). It is generated from the
Swift loader's key tree, constants and enums by `Tests/KinhinKitTests/Config/ConfigSchemaExport.swift`; don't edit it by
hand. After changing the config code, regenerate it:

```bash
KINHIN_UPDATE_CONFIG_SCHEMA=1 swift test --filter ConfigSchemaParityTests
```

`ConfigSchemaParityTests` fails when the file is stale or when the schema and `ConfigLoader.parse` disagree.

## From YAML to JSON

The schema validates the JSON form of the file. A second loader must convert it the way the Swift loader reads it:

- A quoted scalar is a string. A plain one is null (`~`, `null`, empty), a Boolean (`true`, `false` in any of the three
  usual capitalisations), an integer, a float, or else a string.
- `yes`, `no`, `on`, `off` stay strings; Boolean keys accept them, and `off` also stays usable as an enum value.
- Any scalar is accepted where text is expected: `name: 123` is the name `123`.
- A null list entry under a text list is the text `null`, not a missing entry.
- An integer key rejects `4.0` and `"4"`. Integers follow YAML 1.1: `012` is 10 (octal), `1_000` is 1000, `0x1f` is 31.
- `<<` merge keys are expanded, and aliases resolved.
- Top-level `x-` keys are free for notes and anchors.

The Rust daemon sends a config in this form (`Shown::read` in `crates/kinhin-config`), with one difference: a number under a key for text that JSON would write
differently, such as `1.10`, is the text `1.10`.

The Rust loader also accepts `docker.platform: windows/amd64`, which the schema and the Swift loader refuse
([Windows containers](../runtimes.md#windows-containers)), and on Windows a `hyperv:` section and the runtime `hyperV`
([Hyper-V VMs](../runtimes.md#hyper-v-vms)).

The patterns are ECMA-262 regular expressions with the Unicode flag (`\p{L}`) and use lookahead.

## Where the schema and the loader differ

A `version:` above 1 makes the loader ignore unknown keys with a warning. The schema describes version 1: for a newer
file, ignore its "additional property" errors.

On Linux the loader also requires an enabled `docker:` section and rejects `container:` and Tart runtimes. The schema
describes the file, not the host.

## Rules the schema cannot express

The schema accepts a file that breaks one of these; a loader must check them itself. The names match
`LoaderOnlyRules.swift`, which lists the Swift messages for each, and `Tests/Fixtures/config-schema/loader-only/`.

| Rule | What the loader checks |
|------|------------------------|
| `unique-names` | No two accounts, `images:`, webhooks, tasks, route or project patterns share a name (projects ignore case). An image name differs from `image:`, and images advertise distinct labels. |
| `cross-field-limits` | `min_runners`, `warm_pool`, every `min_idle` and their sums fit `max_runners`; pool and Docker floors fit `max` and `max_slots`; at most 2 idle macOS VMs; `runtimes.budget` sums to at most 1; `fast_model` differs from `model`; `eta.max_samples` is at least `eta.min_samples`. |
| `runtime-references` | A runtime named by `default`, a route or a budget has its `container:` or `docker:` section; `default` and routes name an enabled pool; one pool stays enabled. |
| `host-scope` | With a `host` route, every account's scope is a single repository. |
| `forge-and-vm` | GitLab needs `vm.ephemeral: true`; `runners_per_vm` above 1 needs `isolation:` set for a forge without per-runner users. |
| `pool-sharing` | Container pools differ in labels or platform, share an image only with one base, platform, script and toolchain set, and at most one is `default: true`. |
| `derived-labels` | `labels` don't repeat what `toolchains:` derives; image labels reach beyond the fleet's `labels:`. |
| `linux-base` | No `macos` label on a Linux base image. |
| `urls` | Instance, webhook, Ollama, OTLP and Prometheus addresses parse; plain `http` only for loopback or with `allow_insecure_http: true`. |
| `toolchain-selection` | No duplicate entry after trimming; runtimes a tool or stack needs are listed; version pins the installer honours; `releases:` matches `specs`, with a checksum for a pinned version and none for `latest`. |
| `storage-paths` | No `.` or `..`, not `/` or a volume root, no two storage keys equal or nested; no `:` in `toolchain_cache_path`. |
| `host-files` | `telemetry.ca_file` exists and holds certificates. |
| `task-values` | Cron expressions, time zones, durations within bounds, task hosts, `allow_read` paths, and which settings combine (`env` secrets need `strict`, `image` needs a runtime, `inspect_tls` needs the sandbox and hosts to inspect). |
| `image-bake-timeout` | `image_bake_timeout` is between a minute and a day. |
| `image-digest` | An `@sha256:` suffix on a Tart base image has 64 hex digits. |
| `run-flags` | `container.flags` sets none of the `container run` options kinhin passes itself. |
| `quoted-boolean` | A quoted `"yes"`, `"no"`, `"on"` or `"off"` is text, so a Boolean key rejects it. |

The loader also normalises values (trimming, lowercasing `isolation:`, defaults); those are behaviour, not validation,
and are not described here.

# RPC JSON Schema

[rpc.schema.json](rpc.schema.json) is the contract for the daemon's wire messages, [docs/rpc-protocol.md](../rpc-protocol.md): the
envelope, every request and response payload as a `$defs` entry, and `x-methods`, the table from each method to its request and
response type. It is generated from the Swift types by `RPCSchemaExport` (`Tests/KinhinKitTests/Fleet/`) and
never edited by hand. After changing a payload type or adding a method, regenerate it:

```bash
KINHIN_UPDATE_RPC_SCHEMA=1 swift test --filter RPCSchemaTests
```

`RPCSchemaTests` fails when the file is stale, when a sample the Swift encoders write does not validate, and when a payload with
a key removed or retyped does. `RPCSchemaSamples` holds one fully filled sample per type, and `RPCMethod`'s contract is an
exhaustive `switch`, so a new field or method needs its sample before the tests pass. `Tests/Contract` validates every call it
makes to a real daemon against the file.

## Methods of the Rust daemon

[rpc-rust.schema.json](rpc-rust.schema.json) has the methods that only the Rust daemon answers, in the same form. It is written by hand,
because there is no Swift type to generate it from. A reference to a type of the other file starts with its name:
`rpc.schema.json#/$defs/RuntimeID`. `config.schema.json` stands for the whole config, with the types that are generated from that file; a part of it cannot be
referred to. `x-fields` adds optional fields to types of `rpc.schema.json`, by the name of the type. After a change to either file, generate the Rust and Dart types, which are made from both:

```bash
KINHIN_UPDATE_SCHEMA_TYPES=1 cargo test -p kinhin-schema --test codegen
```
