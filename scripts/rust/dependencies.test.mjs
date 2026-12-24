import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { it } from "node:test";
import { dependencyProblems } from "./dependencies.mjs";
import { readWorkspace } from "./workspace.mjs";

const crate = (name, ...dependencies) => ({ name, dependencies });
const on = (name, kind = null) => ({ name, kind, path: `/repo/crates/${name}` });
const testkit = "kinhin-testkit";
const allowed = { low: [], high: ["low"], [testkit]: ["low"] };
const problems = (high, low = [], list = allowed) =>
  dependencyProblems({ packages: [crate("low", ...low), crate("high", ...high), crate(testkit, on("low"))] }, list);

it("accepts listed edges, the testkit in tests, and crates from crates.io", () => {
  const registry = { name: "serde", kind: null };
  assert.deepEqual(problems([on("low"), on("low", "dev"), on(testkit, "dev"), registry], [on(testkit, "dev")]), []);
});

it("refuses an edge that is not in the list, whatever its kind", () => {
  assert.deepEqual(problems([], [on("high")]), ["low must not depend on high (normal dependency)"]);
  assert.deepEqual(problems([], [on("high", "build")]), ["low must not depend on high (build dependency)"]);
  assert.deepEqual(problems([], [on("high", "dev")]), ["low must not depend on high (dev dependency)"]);
});

it("refuses the testkit outside tests, also when the list allows it", () => {
  const refused = "high has a normal dependency on kinhin-testkit, which is for tests only";
  assert.deepEqual(problems([on(testkit)]), [refused]);
  assert.deepEqual(problems([on(testkit, "build")]), [refused.replace("normal", "build")]);
  assert.deepEqual(problems([on(testkit)], [], { ...allowed, high: ["low", testkit] }), [
    "the list lets high depend on kinhin-testkit, which is for tests only",
    refused,
  ]);
});

it("refuses a path that leaves the workspace", () => {
  const outside = { name: "elsewhere", kind: null, path: "/other/elsewhere" };
  assert.deepEqual(problems([outside]), ["high depends on elsewhere by a path outside the workspace"]);
});

it("keeps the list and the workspace in step", () => {
  assert.deepEqual(problems([], [], { low: [], [testkit]: [] }), [
    "high is not in the list",
    "kinhin-testkit must not depend on low (normal dependency)",
  ]);
  assert.deepEqual(problems([], [], { ...allowed, high: ["gone"], old: [] }), [
    "the list lets high depend on gone, which is not a crate",
    "old is in the list but is not a crate of the workspace",
  ]);
});

it("reads the edges of a real workspace, renamed and target-specific ones too", () => {
  const root = mkdtempSync(join(tmpdir(), "kinhin-dependencies-"));
  try {
    writeFileSync(join(root, "Cargo.toml"), '[workspace]\nresolver = "3"\nmembers = ["low", "high"]\n');
    const edge = '[target."cfg(windows)".dependencies]\nother = { path = "../low", package = "low" }\n';
    const tables = { low: "", high: edge };
    for (const [name, table] of Object.entries(tables)) {
      mkdirSync(join(root, name, "src"), { recursive: true });
      writeFileSync(join(root, name, "src", "lib.rs"), "");
      const head = `[package]\nname = "${name}"\nversion = "0.0.0"\nedition = "2024"\n`;
      writeFileSync(join(root, name, "Cargo.toml"), `${head}${table}`);
    }
    const metadata = readWorkspace(join(root, "Cargo.toml"));
    assert.deepEqual(dependencyProblems(metadata, { low: [], high: ["low"] }), []);
    assert.deepEqual(dependencyProblems(metadata, { low: [], high: [] }), [
      "high must not depend on low (normal dependency)",
    ]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
