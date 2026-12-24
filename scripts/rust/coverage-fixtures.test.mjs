// Runs the coverage gate for real on the crates in fixtures/. Needs cargo-llvm-cov and cargo-nextest, and compiles.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, it } from "node:test";
import { fileURLToPath } from "node:url";
import { runCoverage } from "./coverage.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const target = mkdtempSync(join(tmpdir(), "kinhin-fixtures-"));
process.env.CARGO_TARGET_DIR = target;
after(() => rmSync(target, { recursive: true, force: true }));

const gate = (name) => runCoverage({ manifestPath: join(here, "fixtures", name, "Cargo.toml") });

it("passes when the tests together run everything", () => {
  const { problems, total } = gate("covered");
  assert.deepEqual(problems, []);
  assert.ok(total > 0);
});

it("names the file and line of what never ran", () => {
  assert.deepEqual(gate("uncovered").problems, [
    "src/lib.rs:4:36: never ran (to 4:37)",
    "src/lib.rs:8:1: function never ran",
    "src/lib.rs:13:1: function never ran",
  ]);
});

it("passes a crate that has no code", () => {
  assert.deepEqual(gate("empty"), { problems: [], total: 0 });
});
