// The coverage gate: runs the tests under cargo-llvm-cov and fails when a line, function or region never ran.
//
// The gate reads the regions of llvm-cov's report, not its percentages. A generic function, or one that both the unit
// tests and a test in tests/ call, is compiled more than once, and llvm-cov takes the percentage of the best single
// copy. So code whose two halves run in different copies would count as missed. Here a region is covered when it ran in
// any copy. Every line and function that holds code has a region, so all regions covered means all lines and functions
// covered.
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, isAbsolute, join, relative } from "node:path";
import { readWorkspace } from "./workspace.mjs";

/** The only place generated code lives, so the only place an exclusion may name. */
export const generatedFolder = "crates/kinhin-schema/src/generated/";

const codeRegion = 0; // llvm-cov's other kinds are expansions, skipped code, gaps and branches
const libraryKinds = new Set(["lib", "rlib", "dylib", "cdylib", "staticlib", "proc-macro"]);

export function exclusionProblems(exclusions) {
  if (!Array.isArray(exclusions)) return ["the exclusion list must be a JSON array"];
  const problems = [];
  for (const entry of exclusions) {
    const path = typeof entry?.path === "string" ? entry.path : "";
    const label = path || JSON.stringify(entry);
    if (!path.startsWith(generatedFolder) || /\\|(^|\/)\.{1,2}(\/|$)/.test(path)) {
      problems.push(`${label}: only generated code under ${generatedFolder} may be excluded`);
    }
    const reason = typeof entry?.reason === "string" ? entry.reason.trim() : "";
    if (!reason) problems.push(`${label}: an exclusion needs a reason`);
  }
  return problems;
}

/** The path below `folder` with forward slashes, or null when the file is not in it. */
function below(folder, file) {
  const path = relative(folder, file).replaceAll("\\", "/");
  return path === "" || path.startsWith("../") || path === ".." || isAbsolute(path) ? null : path;
}

/** Whether the gate covers a file: the crates' code and what their build scripts write, but not tests/ and the like. */
export function isCounted(file, metadata, packages, exclusions) {
  const folders = packages.map((pkg) => dirname(pkg.manifest_path));
  const wholeWorkspace = packages.length === metadata.packages.length;
  const inCrate = folders.map((folder) => below(folder, file)).find((path) => path !== null);
  if (inCrate === undefined) {
    if (!wholeWorkspace) return false;
    if (below(metadata.workspace_root, file) === null && below(metadata.target_directory, file) === null) return false;
  } else if (/^(tests|benches|examples)\//.test(inCrate)) {
    return false;
  }
  const path = below(metadata.workspace_root, file);
  return !exclusions.some((entry) => (entry.path.endsWith("/") ? path?.startsWith(entry.path) : path === entry.path));
}

/** Finds the code that never ran, in file order. A function that never ran is one entry, not one per region. */
export function uncovered(report, counted) {
  const regions = new Map();
  for (const { functions } of report.data) {
    for (const { filenames, regions: list } of functions) {
      const entry = list.find((region) => region[7] === codeRegion);
      for (const region of list) {
        const [line, column, endLine, endColumn, count, fileIndex, , kind] = region;
        const file = filenames[fileIndex];
        if (kind !== codeRegion || !counted(file)) continue;
        const keyOf = (r) => [filenames[r[5]], ...r.slice(0, 4)].join("\0");
        const key = keyOf(region);
        const known = regions.get(key) ?? { file, line, column, endLine, endColumn, count: 0, entries: new Set() };
        known.count += count;
        known.entries.add(keyOf(entry));
        regions.set(key, known);
      }
    }
  }
  const missed = [];
  for (const [key, region] of regions) {
    if (region.count > 0) continue;
    const isFunction = region.entries.has(key);
    const inMissedFunction = [...region.entries].every((entry) => regions.get(entry)?.count === 0);
    if (isFunction || !inMissedFunction) missed.push({ ...region, isFunction });
  }
  missed.sort((a, b) => (a.file < b.file ? -1 : a.file > b.file ? 1 : a.line - b.line || a.column - b.column));
  return { total: regions.size, missed };
}

/** Runs the gate and returns its problems. `packages` names the crates to test; empty means the whole workspace. */
export function runCoverage({ manifestPath, exclusionsFile, packages = [] }) {
  const exclusions = exclusionsFile ? JSON.parse(readFileSync(exclusionsFile, "utf8")) : [];
  const listProblems = exclusionProblems(exclusions);
  if (listProblems.length > 0) return { problems: listProblems, total: 0 };

  const metadata = readWorkspace(manifestPath);
  const unknown = packages.filter((name) => !metadata.packages.some((pkg) => pkg.name === name));
  if (unknown.length > 0) {
    return { problems: unknown.map((name) => `${name} is not a crate of the workspace`), total: 0 };
  }
  const selected = metadata.packages.filter((pkg) => packages.length === 0 || packages.includes(pkg.name));

  // Without a test build llvm-cov never sees the code, and the gate would pass over it.
  const untested = selected.flatMap((pkg) =>
    pkg.targets
      .filter((target) => !target.test && target.kind.some((kind) => kind === "bin" || libraryKinds.has(kind)))
      .map((target) => `${pkg.name}: target ${target.name} sets test = false, so its code would not be counted`),
  );
  if (untested.length > 0) return { problems: untested, total: 0 };

  const work = mkdtempSync(join(tmpdir(), "kinhin-coverage-"));
  try {
    const output = join(work, "coverage.json");
    const run = (args, stderr) => {
      const stdio = ["inherit", "inherit", stderr];
      const result = spawnSync("cargo", ["llvm-cov", ...args], { stdio, encoding: "utf8" });
      if (result.error) throw result.error;
      return result;
    };
    // No cfg(coverage), so code cannot hide from the gate behind it.
    const tests = ["nextest", "--manifest-path", manifestPath, "--all-features", "--locked", "--no-tests=pass"];
    tests.push("--no-report", "--no-cfg-coverage", "--no-fail-fast");
    tests.push(...(packages.length === 0 ? ["--workspace"] : packages.flatMap((name) => ["--package", name])));
    const tested = run(tests, "inherit");
    if (tested.status !== 0) return { problems: [`the tests failed (exit ${tested.status}): see above`], total: 0 };

    // No built-in file filter: isCounted decides.
    const exportArgs = ["report", "--manifest-path", manifestPath, "--no-default-ignore-filename-regex", "--json"];
    const exported = run([...exportArgs, "--output-path", output], "pipe");
    if (exported.status !== 0) {
      // llvm-cov says this only when no test binary at all holds a function, as in a crate without code.
      if (exported.stderr.includes("no coverage data found")) return { problems: [], total: 0 };
      return { problems: [`${exported.stderr.trimEnd()}\ncargo llvm-cov report failed`], total: 0 };
    }

    const report = JSON.parse(readFileSync(output, "utf8"));
    const { total, missed } = uncovered(report, (file) => isCounted(file, metadata, selected, exclusions));
    const problems = missed.map((region) => {
      const file = below(metadata.workspace_root, region.file) ?? region.file;
      const what = region.isFunction ? "function never ran" : `never ran (to ${region.endLine}:${region.endColumn})`;
      return `${file}:${region.line}:${region.column}: ${what}`;
    });
    return { problems, total };
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}
