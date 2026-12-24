# ai-review

A small Rust program that asks a local Ollama for two things about a diff: a verdict (`approve`,
`request-changes` or `none`, from the decision model `clef-flash` on `POST /v1/systemone`) and a written review
(from the chat model `qwen3:8b` on `POST /api/generate`). It has no dependencies, so it builds with `rustc` alone.

It is the program behind the **AI review** task in the gallery (see [Scheduled and ad-hoc tasks](../../docs/tasks.md)).

## Run it

```bash
rustc --edition 2021 -O src/main.rs -o ai-review
git diff HEAD~1 HEAD > change.diff
./ai-review --diff change.diff --out .
```

Options: `--ollama` (default `127.0.0.1:11434`, loopback only), `--decision-model` (default `clef-flash`),
`--review-model` (default `qwen3:8b`), `--out` (default the current folder).

It writes `decision.json` and `review.md`. Both are written only after both calls succeed.

## Test

```bash
cargo test
```
