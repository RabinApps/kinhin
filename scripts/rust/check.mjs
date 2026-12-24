// The Rust checks that cargo does not have. scripts/rust-check.sh runs them.
//
//   node scripts/rust/check.mjs dependencies
//   node scripts/rust/check.mjs unsafe
//   node scripts/rust/check.mjs coverage [crate ...]
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { runCoverage } from "./coverage.mjs";
import { dependencyProblems } from "./dependencies.mjs";
import { unsafeProblems } from "./unsafe.mjs";
import { readWorkspace } from "./workspace.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const manifestPath = join(root, "Cargo.toml");

const checks = {
  dependencies() {
    const allowed = JSON.parse(readFileSync(join(root, "crates", "allowed-dependencies.json"), "utf8"));
    const problems = dependencyProblems(readWorkspace(manifestPath), allowed);
    const hint = "The allowed edges are in crates/allowed-dependencies.json and docs/plans/rust-flutter/rust-core.md.";
    return { problems, hint, passed: "every crate dependency is allowed" };
  },
  unsafe() {
    return { problems: unsafeProblems(readWorkspace(manifestPath)), passed: "no unsafe code" };
  },
  coverage(packages) {
    const exclusionsFile = join(root, "crates", "coverage-exclusions.json");
    const { problems, total } = runCoverage({ manifestPath, exclusionsFile, packages });
    const hint = "All lines, functions and regions must run in a test: see \"Rust\" in CONTRIBUTING.md.";
    return { problems, hint, passed: total === 0 ? "no code to cover yet" : `all ${total} regions ran` };
  },
};

const [name, ...args] = process.argv.slice(2);
if (!Object.hasOwn(checks, name ?? "")) {
  console.error(`usage: check.mjs ${Object.keys(checks).join("|")} [crate ...]`);
  process.exit(2);
}
const { problems, hint, passed } = checks[name](args);
if (problems.length > 0) {
  for (const problem of problems) console.error(problem);
  console.error(`rust ${name}: ${problems.length} problem(s)${hint ? `. ${hint}` : ""}`);
  process.exit(1);
}
console.log(`rust ${name}: ${passed}`);
